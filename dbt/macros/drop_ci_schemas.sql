{% macro drop_ci_schemas() %}
    {% if target.name != 'ci' %}
        {{ exceptions.raise_compiler_error("drop_ci_schemas only runs against the ci target") }}
    {% endif %}

    {% for layer in ['SILVER', 'GOLD'] %}
        {% set schema_name = target.database ~ '.' ~ (target.schema | upper) ~ '_' ~ layer %}
        {% do run_query('drop schema if exists ' ~ schema_name ~ ' cascade') %}
        {{ log('Dropped ' ~ schema_name, info=true) }}
    {% endfor %}
{% endmacro %}