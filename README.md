# Mastodon-instance stats dashboard

Minimale Jekyll-site met statistieken over Mastodon-instances. Prototype.

| Pad           | Instance             | Stijl          |
|---------------|----------------------|----------------|
| `/`           | `social.overheid.nl` | rijksoverheid.nl (`assets/css/main.css`, `_layouts/default.html`) |
| `/codefornl/` | `social.codefor.nl`  | codefor.nl (`assets/css/codefornl.css`, `_layouts/codefornl.html`) |

Elke instance heeft eigen data, eigen ruwe JSON (`/stats.json`, `/codefornl/stats.json`),
eigen layout en eigen stylesheet; alleen de dashboard-markup (`_includes/dashboard.html`) is gedeeld.

## Hoe het werkt

Een GitHub Action ([.github/workflows/build.yml](.github/workflows/build.yml)) draait dagelijks
om 01:00 UTC (02:00 Nederlandse wintertijd), bij elke push naar `main` en handmatig:

1. `scripts/fetch_stats.rb` haalt per instance de lokale publieke timeline op en schrijft `_data/stats/<sleutel>.json`;
2. Jekyll rendert die data statisch in de HTML (geen API-requests naar de instance per bezoek, wel worden profielfoto's van de mediaserver van de instance geladen; kleine scripts voor de woordwolk en het kaartje bij de posttijden; zonder JavaScript blijft alles leesbaar);
3. de site gaat naar GitHub Pages.

`_data/stats/` wordt niet gecommit; het ontstaat bij elke build. Faalt één instance, dan
worden de andere nog opgehaald maar faalt de run, zodat de vorige deploy blijft staan.

## Lokaal

```sh
ruby scripts/fetch_stats.rb            # alle instances; of bv. `... codefornl`
bundle exec jekyll serve   # http://localhost:4000
```

Instellingen per instance (hostname, periode, limieten, filter) staan onder `instances:` in
`_config.yml`; welke map welke instance toont staat onder `defaults:`. Schermt een instance de
publieke timeline af, zet dan het repo-secret dat zijn `token_env` noemt
(`MASTODON_TOKEN` resp. `MASTODON_TOKEN_CODEFORNL`).

## Opbouw

- `scripts/fetch_stats.rb` — telt hashtags per post en per account (boosts niet meegeteld), en woorden voor de woordwolk (zonder hashtags, links, mentions en de stopwoorden uit `scripts/stopwords.txt`; per instance aan te vullen met `stopwords:` en `words:` voor het aantal).
- `assets/css/main.css` — design system in rijksoverheid.nl-stijl: palet, semantische tokens (licht/donker), schalen, componenten `.page-header`, `.card`, `.stat`, `.bar-list`.
- `_includes/bar-list.html` — herbruikbare staafjes-lijst.
- `_includes/post-times.html` + `assets/js/post-times.js` — posttijden: dagen (zo–za) als kolommen × 24 uren als rijen, een bolletje per post (Nederlandse tijd), grootte naar interacties (favorieten + boosts + reacties); posts met een gefilterde hashtag licht eronder. Hover of tik toont de post (tekst uit `post_index` in de data, ingekort; bij een inhoudswaarschuwing alleen die).
- `_includes/word-cloud.html` + `assets/js/word-cloud.js` — woordwolk; lettergrootte via `--w`, het script plaatst de woorden langs een spiraal vanuit het midden (grootste eerst, kleine vullen de gaten).
- `_includes/dashboard.html` — het dashboard; `index.md` en `codefornl/index.md` laden het in hun eigen layout.
- `stats.json`, `codefornl/stats.json` — publiceren de ruwe data per instance.
