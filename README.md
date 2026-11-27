# Mastodon-instance stats dashboard

Minimale Jekyll-site met statistieken over een Mastodon-instance (nu: `social.overheid.nl`),
in de stijl van rijksoverheid.nl. Prototype.

## Hoe het werkt

Een GitHub Action ([.github/workflows/build.yml](.github/workflows/build.yml)) draait dagelijks
om 01:00 UTC (02:00 Nederlandse wintertijd), bij elke push naar `main` en handmatig:

1. `scripts/fetch_stats.rb` haalt de lokale publieke timeline op en schrijft `_data/stats.json`;
2. Jekyll rendert die data statisch in de HTML (geen JavaScript, geen hits op de instance per bezoek);
3. de site gaat naar GitHub Pages. De ruwe data staat ook op `/stats.json`.

`_data/stats.json` wordt niet gecommit; het ontstaat bij elke build.

## Lokaal

```sh
ruby scripts/fetch_stats.rb
bundle exec jekyll serve   # http://localhost:4000
```

Instellingen (instance, periode, limieten) staan onder `mastodon:` in `_config.yml`.
Schermt een instance de publieke timeline af, zet dan het repo-secret `MASTODON_TOKEN`.

## Opbouw

- `scripts/fetch_stats.rb` — telt hashtags per post en per account (boosts niet meegeteld).
- `assets/css/main.css` — design system in rijksoverheid.nl-stijl: palet, semantische tokens (licht/donker), schalen, componenten `.page-header`, `.card`, `.stat`, `.bar-list`.
- `_includes/bar-list.html` — herbruikbare staafjes-lijst.
- `index.md` — het dashboard; `stats.json` — publiceert de ruwe data.
