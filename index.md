---
layout: default
title: Hashtags
---
{%- assign d = site.data.stats -%}
<header class="page-header">
  <div class="container">
    <h1>Hashtags</h1>
    <p class="page-header__meta">
      Op <a href="https://{{ site.mastodon.instance }}">{{ site.mastodon.instance }}</a>,
      afgelopen {{ d.period_days }} dagen
      ({{ d.period_start | date: "%-d-%-m-%Y" }} – {{ d.generated_at | date: "%-d-%-m-%Y" }}).
      {% unless d.complete %}Onvolledig: oudste post {{ d.oldest_post | date: "%-d-%-m-%Y" }}.{% endunless %}
    </p>
  </div>
</header>

<main class="page-body container">
{% if d %}
  <section class="grid">
    <div class="card stat"><div class="stat__label">Posts</div><div class="stat__value">{{ d.posts }}</div></div>
    <div class="card stat"><div class="stat__label">Actieve accounts</div><div class="stat__value">{{ d.active_accounts }}</div></div>
    <div class="card stat"><div class="stat__label">Posts met hashtag</div><div class="stat__value">{% if d.posts > 0 %}{{ d.posts_with_tags | times: 100.0 | divided_by: d.posts | round }}%{% else %}–{% endif %}</div></div>
    <div class="card stat"><div class="stat__label">Unieke hashtags</div><div class="stat__value">{{ d.distinct_tags }}</div></div>
  </section>

  <section class="grid grid--wide">
    <div class="card">
      <h2>Meest gebruikt</h2>
      <p class="muted">Aantal posts met de hashtag.</p>
      {% include bar-list.html items=d.tags_by_uses key="uses" %}
    </div>
    <div class="card">
      <h2>Breedst gedragen</h2>
      <p class="muted">Aantal verschillende accounts dat de hashtag gebruikte.</p>
      {% include bar-list.html items=d.tags_by_accounts key="accounts" %}
    </div>
  </section>
{% else %}
  <div class="card">Nog geen data. Draai eerst <code>ruby scripts/fetch_stats.rb</code>.</div>
{% endif %}
</main>
