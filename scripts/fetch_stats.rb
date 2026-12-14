#!/usr/bin/env ruby
# frozen_string_literal: true

# Haalt per instance (zie `instances:` in _config.yml) de lokale publieke
# timeline op over de afgelopen N dagen, telt hashtags en woorden en schrijft
# _data/stats/<sleutel>.json.
# Draait dagelijks en bij elke deploy in de GitHub Action, vóór `jekyll build`.
#
# Gebruik:   ruby scripts/fetch_stats.rb [sleutel ...]   (zonder sleutels: alle)
# Optioneel: token in de env-var die `token_env` noemt, als een instance de
#            publieke timeline afschermt. Alleen Ruby stdlib.

require "cgi"
require "fileutils"
require "json"
require "net/http"
require "set"
require "time"
require "uri"
require "yaml"
require "zlib"

ROOT      = File.expand_path("..", __dir__)
CONFIG    = YAML.load_file(File.join(ROOT, "_config.yml"))
INSTANCES = CONFIG.fetch("instances")
# Posttijden in de tijdzone van de site (dag en uur zoals een Nederlandse lezer ze kent)
ENV["TZ"] = CONFIG.fetch("timezone", "Europe/Amsterdam")
STOPWORDS = File.readlines(File.join(__dir__, "stopwords.txt"), chomp: true)
                .map(&:strip).reject { |l| l.empty? || l.start_with?("#") }.to_set

def get(uri, token)
  req = Net::HTTP::Get.new(uri)
  req["Accept"] = "application/json"
  req["User-Agent"] = "mastodon-instance-stats-dashboard"
  req["Authorization"] = "Bearer #{token}" if token
  res = Net::HTTP.start(uri.host, uri.port, use_ssl: true) { |http| http.request(req) }
  raise "#{res.code} bij #{uri}: #{res.body[0, 200]}" unless res.is_a?(Net::HTTPSuccess)
  res
end

# Weergavenaam zonder custom-emoji-shortcodes (:blobcat:); valt terug op de accountnaam
def display_name(account)
  name = account["display_name"].to_s.gsub(/:[a-z0-9_]+:/i, "").strip
  name.empty? ? account["acct"] : name
end

# Leesbare tekst van een post voor de hover bij de posttijden: links als hun
# zichtbare tekst, ingekort. Met een inhoudswaarschuwing alleen die waarschuwing.
def excerpt(status, max = 240)
  cw = status["spoiler_text"].to_s.strip
  return "Inhoudswaarschuwing: #{cw}" unless cw.empty?

  html = status["content"].to_s
             .gsub(%r{<span class="invisible">.*?</span>}im, "")
             .gsub(%r{<br\s*/?>}i, "\n")
             .gsub(%r{</p>\s*<p>}i, "\n\n")
  text = CGI.unescapeHTML(html.gsub(/<[^>]+>/, "")).strip
  text = "#{text[0, max].rstrip}…" if text.length > max
  text = "(alleen media)" if text.empty? && status["media_attachments"].to_a.any?
  text
end

# Alle #woorden in de platte tekst van een post, ook als Mastodon ze niet als
# hashtag heeft herkend; alleen voor het filter, niet voor de ranglijsten
def text_tags(status)
  CGI.unescapeHTML(status["content"].to_s.gsub(/<[^>]+>/, " "))
     .scan(/#([\p{L}\p{N}_]+)/).flatten.map(&:downcase).uniq
end

# Woorden uit de tekst van een post, zonder links, mentions, hashtags, URL's,
# custom emoji en stopwoorden; elk woord één keer per post
def words(status, stopwords)
  text = status["content"].to_s
             .gsub(%r{<a\b[^>]*>.*?</a>}im, " ")   # links, mentions en hashtags
             .gsub(%r{<br\s*/?>|</p>}i, " ")
             .gsub(/<[^>]+>/, "")
  text = CGI.unescapeHTML(text)
            .gsub(%r{\bhttps?://\S+|\bwww\.\S+}i, " ")
            .gsub(/[#@]\S+/, " ")
            .gsub(/:[a-z0-9_]+:/i, " ")
  text.downcase
      .scan(/\p{L}[\p{L}\p{M}\p{N}]*(?:['’-]\p{L}[\p{L}\p{M}\p{N}]*)*/)
      .map { |w| w.tr("’", "'") }
      .reject { |w| w.length < 3 || stopwords.include?(w) }
      .uniq
end

# Woordwolk: de meest gebruikte woorden, met een schaal 0..1 (logaritmisch,
# zodat één uitschieter de rest niet wegdrukt). Volgorde: groot in het midden,
# klein aan de randen (afwisselend links en rechts aangevuld), met een vaste
# hash als ruis zodat het geen strak verloop wordt en niet per dag verspringt
def word_cloud(counts, limit)
  top = counts.map { |w, c| { "name" => w, "uses" => c[:uses], "accounts" => c[:accounts].size } }
              .sort_by { |w| [-w["uses"], -w["accounts"], w["name"]] }
              .first(limit)
  return [] if top.empty?

  max = Math.log(top.first["uses"] + 1)
  min = Math.log(top.last["uses"] + 1)
  top.each { |w| w["scale"] = max == min ? 1.0 : ((Math.log(w["uses"] + 1) - min) / (max - min)).round(2) }
  cloud = []
  top.sort_by { |w| [-(w["scale"] + (Zlib.crc32(w["name"]) % 100) / 400.0), w["name"]] }
     .each_with_index { |w, i| i.even? ? cloud.push(w) : cloud.unshift(w) }
  cloud
end

# Posttijden: 7 dagen (zondag eerst) × 24 uur; per post een bolletje met
# x = vaste ruis uit het post-id (hagelschot), y = moment binnen het uur,
# i = interacties (favorieten + boosts + reacties) en s = grootte 0..1 (wortel,
# zodat één populaire post de rest niet tot puntjes reduceert).
# Een bolletje is [x, y, i, s, "uu:mm", f, n]; days[d]["hours"][h] is de lijst
# bolletjes; n verwijst naar data["post_index"] (tekst voor de hover).
# Met mark: true krijgen posts met een gefilterde hashtag f = 1 (lichte kleur);
# die staan per uur vooraan, zodat de gewone posts eroverheen getekend worden.
# "posts" per dag telt alleen de gewone posts, "marked" de gefilterde.
def post_times(dots, mark: false)
  max = Math.sqrt(dots.map { |d| d[:i] }.max || 0)
  days = Array.new(7) { { "posts" => 0, "marked" => 0, "hours" => Array.new(24) { [] } } }
  dots.sort_by { |d| mark && d[:filtered] ? 0 : 1 }.each do |d|
    t = d[:time]
    x = (0.08 + 0.84 * (Zlib.crc32(d[:id]) % 1000) / 1000.0).round(3)
    y = (0.12 + 0.76 * (t.min * 60 + t.sec) / 3600.0).round(3)
    s = max.zero? ? 0 : (Math.sqrt(d[:i]) / max).round(2)
    f = mark && d[:filtered] ? 1 : 0
    days[t.wday][f == 1 ? "marked" : "posts"] += 1
    days[t.wday]["hours"][t.hour] << [x, y, d[:i], s, t.strftime("%H:%M"), f, d[:n]]
  end
  # Legenda: vaste aantallen interacties met hun grootte op dezelfde schaal
  legend = [1, 20, 50, 100].map { |n| [n, max.zero? ? 0 : (Math.sqrt(n) / max).round(2)] }
  { "max_interactions" => dots.map { |d| d[:i] }.max || 0, "legend" => legend, "days" => days }
end

def rankings(list, top)
  {
    "tags_by_recent" => list.sort_by { |t| [-Time.parse(t["last_used"]).to_i, t["name"]] }.first(top),
    "tags_by_uses" => list.sort_by { |t| [-t["uses"], -t["accounts"], t["name"]] }.first(top),
    "tags_by_accounts" => list.sort_by { |t| [-t["accounts"], -t["uses"], t["name"]] }.first(top)
  }
end

def fetch_instance(key, config)
  instance  = config.fetch("instance")
  days      = config.fetch("days", 30)
  max_pages = config.fetch("max_pages", 250)
  top       = config.fetch("top", 15)
  token     = config["token_env"] && ENV[config["token_env"]].to_s.then { |t| t.empty? ? nil : t }
  # Hashtags die de schakelaar op de pagina kan verbergen (bv. wegnummers als a15, n228)
  filter    = config["filter"] && Regexp.new(config["filter"], Regexp::IGNORECASE)
  limit     = config.fetch("words", 60) # aantal woorden in de woordwolk
  stopwords = STOPWORDS | config.fetch("stopwords", []).map(&:downcase)

  now   = Time.now.utc
  since = now - days * 86_400

  tags     = Hash.new { |h, k| h[k] = { uses: 0, accounts: {}, last_used: nil } }
  new_word = ->(h, k) { h[k] = { uses: 0, accounts: {} } }
  words_all      = Hash.new(&new_word)
  words_filtered = Hash.new(&new_word) # zonder posts met een gefilterde hashtag
  dots = []
  post_index = []
  post_avatars = []
  avatar_ids = {}
  accounts = {}
  posts = tagged = pages = 0
  oldest = nil
  complete = false
  uri = URI("https://#{instance}/api/v1/timelines/public?local=true&limit=40")

  while uri && pages < max_pages
    res = get(uri, token)
    batch = JSON.parse(res.body)
    pages += 1

    batch.each do |status|
      created = Time.parse(status["created_at"])
      if created < since
        complete = true
        break
      end
      next if status["reblog"] # boosts tellen niet als eigen post

      posts += 1
      oldest = created
      names = status.fetch("tags", []).map { |t| t["name"].downcase }.uniq

      account = status["account"]
      acct = account["acct"]
      # Timeline loopt van nieuw naar oud: de eerste post is de laatste
      accounts[acct] ||= {
        "acct" => acct,
        "name" => display_name(account),
        "url" => account["url"],
        "avatar" => account["avatar_static"],
        "posts" => 0,
        "unfiltered_posts" => 0, # posts zonder hashtag die het filter verbergt
        "last_post" => created.iso8601
      }
      accounts[acct]["posts"] += 1
      # Het filter kijkt ook naar #woorden in de tekst die Mastodon niet als hashtag
      # herkent, zoals "(#A15)" (een haakje ervoor maakt er geen hashtag van)
      filtered = filter && (names + text_tags(status)).any? { |n| n.match?(filter) }
      accounts[acct]["unfiltered_posts"] += 1 unless filtered
      # Voor de hover: [naam, url, tijd, tekst, favorieten, boosts, reacties, avatar];
      # avatar is een index in data["post_avatars"] (één url per account)
      avatar = avatar_ids[acct] ||= (post_avatars << account["avatar_static"]).size - 1
      post_index << [display_name(account), status["url"], created.iso8601, excerpt(status),
                     status["favourites_count"].to_i, status["reblogs_count"].to_i, status["replies_count"].to_i, avatar]
      dot = {
        n: post_index.size - 1,
        id: status["id"].to_s,
        time: created.localtime,
        i: %w[favourites_count reblogs_count replies_count].sum { |k| status[k].to_i },
        filtered: filtered
      }
      dots << dot
      words(status, stopwords).each do |w|
        [words_all, (words_filtered unless filtered)].compact.each do |counts|
          counts[w][:uses] += 1
          counts[w][:accounts][acct] = true
        end
      end
      tagged += 1 unless names.empty?
      names.each do |name|
        tags[name][:uses] += 1
        tags[name][:accounts][acct] = true
        # Timeline loopt van nieuw naar oud: de eerste keer is het laatste gebruik
        tags[name][:last_used] ||= created
      end
    end
    complete = true if batch.empty?
    break if complete

    # Volgende pagina via de Link-header (rel="next")
    nxt = res["Link"].to_s[/<([^>]+)>;\s*rel="next"/, 1]
    uri = nxt && URI(nxt)
    sleep 0.2 # vriendelijk voor de server
  end

  all = tags.map do |name, t|
    {
      "name" => name,
      "url" => "https://#{instance}/tags/#{URI.encode_www_form_component(name)}",
      "uses" => t[:uses],
      "accounts" => t[:accounts].size,
      "last_used" => t[:last_used].iso8601
    }
  end

  data = {
    "instance" => instance,
    "generated_at" => now.iso8601,
    "period_days" => days,
    "period_start" => since.iso8601,
    "oldest_post" => oldest&.iso8601,
    "complete" => complete,
    "posts" => posts,
    "posts_with_tags" => tagged,
    "active_accounts" => accounts.size,
    "distinct_tags" => all.size,
    "filter" => filter&.source
  }

  data["all"] = rankings(all, top)
  data["filtered"] = rankings(filter ? all.reject { |t| t["name"].match?(filter) } : all, top)

  # Accounts per variant; "filtered" telt alleen posts zonder gefilterde hashtag
  # (zo verdwijnen bv. de verkeersberichten met wegnummers)
  account_list = lambda do |field|
    accounts.values
            .map { |a| a.slice("acct", "name", "url", "avatar", "last_post").merge("posts" => a[field]) }
            .reject { |a| a["posts"].zero? }
            .sort_by { |a| [-a["posts"], a["acct"].downcase] }
  end
  data["all"]["accounts"] = account_list.call("posts")
  data["filtered"]["accounts"] = account_list.call("unfiltered_posts")
  data["all"]["words"] = word_cloud(words_all, limit)
  data["filtered"]["words"] = word_cloud(filter ? words_filtered : words_all, limit)
  # Posttijden: in de gefilterde variant staan gefilterde posts er licht onder
  data["post_index"] = post_index
  data["post_avatars"] = post_avatars
  data["all"]["post_times"] = post_times(dots)
  data["filtered"]["post_times"] = post_times(dots, mark: !filter.nil?)

  out = File.join(ROOT, "_data", "stats", "#{key}.json")
  FileUtils.mkdir_p(File.dirname(out))
  File.write(out, JSON.pretty_generate(data) + "\n")
  warn "#{key}: #{posts} posts, #{all.size} hashtags, #{words_all.size} woorden, #{pages} pagina's#{complete ? '' : ' (afgekapt op max_pages)'} → #{out}"
end

keys = ARGV.empty? ? INSTANCES.keys : ARGV
failed = []
keys.each do |key|
  fetch_instance(key, INSTANCES.fetch(key))
rescue StandardError => e
  # Een falende instance houdt de andere niet tegen; wel faalt de run aan het eind,
  # zodat de vorige (complete) deploy van de site blijft staan.
  warn "#{key}: #{e.class}: #{e.message}"
  failed << key
end
abort "Mislukt: #{failed.join(', ')}" unless failed.empty?
