{% materialization cortex_agent, adapter='snowflake' -%}
  {%- set original_query_tag = set_query_tag() -%}
  {%- set target_relation = api.Relation.create(identifier=model['alias'], schema=schema, database=database, type='view') -%}
  {%- set comment = sf_ai.object_comment(config.get('comment', default=none)) -%}
  {%- set profile = config.get('profile', default=none) -%}

  {#- An agent's monitoring traces (SNOWFLAKE.LOCAL.GET_AI_OBSERVABILITY_EVENTS)
      belong to the agent object, so CREATE OR REPLACE would hide every earlier
      trace on each build. Update an existing agent in place instead; use
      --full-refresh to replace it deliberately. -#}
  {%- set existing_agents = run_query(
      "show agents like " ~ sf_ai.sql_string(model['alias']) ~ " in schema " ~ database ~ "." ~ schema
  ) -%}
  {%- set ns = namespace(exists=false) -%}
  {%- for row in existing_agents.rows -%}
    {%- if row['name'] | upper == model['alias'] | upper -%}
      {%- set ns.exists = true -%}
    {%- endif -%}
  {%- endfor -%}
  {%- set replace_agent = should_full_refresh() or not ns.exists -%}

  {{ run_hooks(pre_hooks) }}

  {% if replace_agent %}
  {% call statement('main') -%}
    create or replace agent {{ target_relation }}
    {{ sf_ai.comment_clause(comment) }}
    {{ sf_ai.profile_clause(profile) }}
    from specification
$$
{{ sql | trim }}
$$;
  {%- endcall %}
  {% else %}
  {% call statement('main') -%}
    alter agent {{ target_relation }} modify live version set specification =
$$
{{ sql | trim }}
$$;
  {%- endcall %}
  {%- if comment is not none and comment != '' %}
  {% call statement('set_comment') -%}
    alter agent {{ target_relation }} set {{ sf_ai.comment_clause(comment) }}
  {%- endcall %}
  {%- endif %}
  {%- if profile is not none and profile != '' %}
  {% call statement('set_profile') -%}
    alter agent {{ target_relation }} set {{ sf_ai.profile_clause(profile) }}
  {%- endcall %}
  {%- endif %}
  {% endif %}

  {{ run_hooks(post_hooks) }}

  {%- do unset_query_tag(original_query_tag) -%}
  {%- do return({'relations': [target_relation]}) -%}
{%- endmaterialization %}
