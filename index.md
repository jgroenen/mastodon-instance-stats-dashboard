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
      ({{ d.period_start | date: "%s" | date: "%-d-%-m-%Y" }} – {{ d.generated_at | date: "%s" | date: "%-d-%-m-%Y" }}, snapshot {{ d.generated_at | date: "%s" | date: "%H:%M" }}).
      {% unless d.complete %}Onvolledig: oudste post {{ d.oldest_post | date: "%s" | date: "%-d-%-m-%Y %H:%M" }}.{% endunless %}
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

  {%- if d.filter %}
  <label class="toggle">
    <input type="checkbox" id="hide-filtered" checked>
    Verberg hashtags met nummers (zoals wegnummers a15, n228)
  </label>
  {%- endif %}

  {%- assign variants = "filtered,all" | split: "," %}
  {%- for variant in variants %}
  {%- assign r = d[variant] %}
  <section class="grid grid--wide ranking ranking--{{ variant }}">
    <div class="card ranking__card">
      <h2>Meest recent</h2>
      <p class="muted">Laatst gebruikte hashtags.</p>
      {% include recent-list.html items=r.tags_by_recent %}
    </div>
    <div class="card ranking__card">
      <h2>Breedst gedragen</h2>
      <p class="muted">Aantal verschillende accounts dat de hashtag gebruikte.</p>
      {% include bar-list.html items=r.tags_by_accounts key="accounts" %}
    </div>
    <div class="card ranking__card">
      <h2>Meest gebruikt</h2>
      <p class="muted">Aantal posts met de hashtag.</p>
      {% include bar-list.html items=r.tags_by_uses key="uses" %}
    </div>
  </section>
  {%- endfor %}
{% else %}
  <div class="card">Nog geen data. Draai eerst <code>ruby scripts/fetch_stats.rb</code>.</div>
{% endif %}
</main>
