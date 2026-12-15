locals {
  dataset    = var.env == "development" ? "node-js-metrics-dev" : "node-js-metrics-prod"
  interval_m = max(floor(var.interval / 60), 1)

  eval_interval_minutes = 2
  trigger_from_n_runs   = 2
  notifier_ids          = var.notifier_ids != null ? var.notifier_ids : [data.aws_ssm_parameter.axiom_platform_warnings_notifier_id[0].value]

  where_clauses = join("\n", concat(
    ["| where `service.name` == \"${var.service_name}\""],
    [for k, v in var.filters : "| where `${k}` == \"${v}\""],
  ))

  # Counts over the whole lookback, then one ratio. A per-minute ratio averaged over the range went above
  # 100% when a failure was counted in the minute after its request.
  numerator_count_query = <<-EOT
    `${local.dataset}`:`${var.numerator_metric}`
    ${local.where_clauses}
    | align using sum
    | group using sum
  EOT

  ratio_pct_query = <<-EOT
    (
      ${indent(2, trimspace(local.numerator_count_query))},
      `${local.dataset}`:`${var.denominator_metric}`
      ${local.where_clauses}
      | align using sum
      | group using sum
    )
    | compute ratio_pct using /
    | map * 100
  EOT

  # Ratio times the gate (1 when the lookback has enough numerator events, else 0), so a 1-of-1 failure
  # at low volume does not open the monitor.
  ratio_query = var.min_numerator_count == 0 ? local.ratio_pct_query : <<-EOT
    (
      ${indent(2, trimspace(local.ratio_pct_query))},
      ${indent(2, trimspace(local.numerator_count_query))}
      | map is::gte(${var.min_numerator_count})
    )
    | compute ratio using *
  EOT

  summary = var.summary != null ? var.summary : var.name
}
