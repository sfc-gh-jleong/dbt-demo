"""Lint-only stand-ins for dbt_utils macros so sqlfluff's jinja templater can render models
without `dbt deps` or a Snowflake connection. Never used by dbt itself."""


def generate_surrogate_key(field_list):
    return "md5(" + " || '-' || ".join(f"coalesce(cast({f} as varchar), '')" for f in field_list) + ")"
