#!/usr/bin/env ruby
# frozen_string_literal: true

# Haalt de lokale publieke timeline van een Mastodon-instance op over de
# afgelopen N dagen, telt hashtags en schrijft _data/stats.json.
# Draait dagelijks en bij elke deploy in de GitHub Action, vóór `jekyll build`.
#
# Gebruik:   ruby scripts/fetch_stats.rb
# Optioneel: MASTODON_TOKEN=... als de instance de publieke timeline afschermt.
# Alleen Ruby stdlib.

require "json"
require "net/http"
require "time"
require "uri"
require "yaml"

ROOT   = File.expand_path("..", __dir__)
CONFIG = YAML.load_file(File.join(ROOT, "_config.yml")).fetch("mastodon")

INSTANCE  = CONFIG.fetch("instance")
DAYS      = CONFIG.fetch("days", 30)
MAX_PAGES = CONFIG.fetch("max_pages", 250)
TOP       = CONFIG.fetch("top", 15)
TOKEN     = ENV["MASTODON_TOKEN"]
# Hashtags die de schakelaar op de pagina kan verbergen (bv. wegnummers als a15, n228)
FILTER    = CONFIG["filter"] && Regexp.new(CONFIG["filter"], Regexp::IGNORECASE)

def get(uri)
  req = Net::HTTP::Get.new(uri)
  req["Accept"] = "application/json"
  req["User-Agent"] = "mastodon-instance-stats-dashboard"
  req["Authorization"] = "Bearer #{TOKEN}" if TOKEN
  res = Net::HTTP.start(uri.host, uri.port, use_ssl: true) { |http| http.request(req) }
  raise "#{res.code} bij #{uri}: #{res.body[0, 200]}" unless res.is_a?(Net::HTTPSuccess)
  res
end

now   = Time.now.utc
since = now - DAYS * 86_400

tags     = Hash.new { |h, k| h[k] = { uses: 0, accounts: {}, last_used: nil } }
accounts = {}
posts = tagged = pages = 0
oldest = nil
complete = false
uri = URI("https://#{INSTANCE}/api/v1/timelines/public?local=true&limit=40")

while uri && pages < MAX_PAGES
  res = get(uri)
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
    acct = status.dig("account", "acct")
    accounts[acct] = true

    names = status.fetch("tags", []).map { |t| t["name"].downcase }.uniq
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
    "url" => "https://#{INSTANCE}/tags/#{URI.encode_www_form_component(name)}",
    "uses" => t[:uses],
    "accounts" => t[:accounts].size,
    "last_used" => t[:last_used].iso8601
  }
end

data = {
  "instance" => INSTANCE,
  "generated_at" => now.iso8601,
  "period_days" => DAYS,
  "period_start" => since.iso8601,
  "oldest_post" => oldest&.iso8601,
  "complete" => complete,
  "posts" => posts,
  "posts_with_tags" => tagged,
  "active_accounts" => accounts.size,
  "distinct_tags" => all.size,
  "filter" => FILTER&.source
}

def rankings(list)
  {
    "tags_by_recent" => list.sort_by { |t| [-Time.parse(t["last_used"]).to_i, t["name"]] }.first(TOP),
    "tags_by_uses" => list.sort_by { |t| [-t["uses"], -t["accounts"], t["name"]] }.first(TOP),
    "tags_by_accounts" => list.sort_by { |t| [-t["accounts"], -t["uses"], t["name"]] }.first(TOP)
  }
end

data["all"] = rankings(all)
data["filtered"] = rankings(FILTER ? all.reject { |t| t["name"].match?(FILTER) } : all)

out = File.join(ROOT, "_data", "stats.json")
Dir.mkdir(File.dirname(out)) unless Dir.exist?(File.dirname(out))
File.write(out, JSON.pretty_generate(data) + "\n")
warn "#{posts} posts, #{all.size} hashtags, #{pages} pagina's#{complete ? '' : ' (afgekapt op max_pages)'} → #{out}"
