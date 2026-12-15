locals {
  dataset       = var.env == "development" ? "node-js-metrics-dev" : "node-js-metrics-prod"
  range_minutes = var.range_minutes != null ? var.range_minutes : (var.interval != null ? var.interval / 60 : 15)
  # Align is clock-aligned, not sliding: at 10:07 the 10:00–10:10 avg is still open, so
  # Axiom needs 09:50–10:00 still inside the lookback. Buffer keeps range wider than align.
  align_buffer_minutes = 5
  align_minutes        = local.range_minutes - local.align_buffer_minutes
  percentile           = tonumber(trimprefix(var.latency_percentile, "p")) / 100

  trigger_from_n_runs = 2
  notifier_ids        = var.notifier_ids != null ? var.notifier_ids : [data.aws_ssm_parameter.axiom_platform_warnings_notifier_id[0].value]

  error_rate_summary = "Error rate for ${var.name} is over ${var.error_rate_target}% (${var.env})"
  latency_summary    = "${var.latency_percentile} latency for ${var.name} is over ${var.latency_target}s (${var.env})"

  where_clauses = join("\n", concat(
    ["| where `service.name` == \"${var.service_name}\""],
    [for k, v in var.filters : "| where `${k}` == \"${v}\""],
  ))

  # avg of 1m p95s over a complete (range-5)m bucket. Clock-aligned; Datadog avg(last_10m):p95 at default 15m range.
  # Failed calls are left out: a client timeout would pin p95 at the timeout and fire together with error rate.
  latency_query = <<-EOT
    `${local.dataset}`:`fgr.http.client.request`
    ${local.where_clauses}
    | where `http_status_class` != "${var.error_status_class}"
    | bucket to 1m using interpolate_delta_histogram(${local.percentile})
    | map / 1000
    | align to ${local.align_minutes}m using avg
  EOT

  # Error calls per bucket, counted from the histogram. `map rate` on this histogram is the rate of summed ms,
  # which weights each call by its duration (one 10s timeout counted like 40 fast calls).
  error_count_query = <<-EOT
    `${local.dataset}`:`fgr.http.client.request`
    ${local.where_clauses}
    | where `http_status_class` == "${var.error_status_class}"
    | bucket to ${local.align_minutes}m using interpolate_delta_histogram(count)
    | group using sum
  EOT

  # Share of calls. fill::const(0) keeps a bucket without errors at 0 instead of dropping it. A range without
  # any error series returns no data, as before.
  error_pct_query = <<-EOT
    (
      ${indent(2, trimspace(local.error_count_query))}
      | map fill::const(0),
      `${local.dataset}`:`fgr.http.client.request`
      ${local.where_clauses}
      | bucket to ${local.align_minutes}m using interpolate_delta_histogram(count)
      | group using sum
    )
    | compute error_pct using /
    | map * 100
  EOT

  # Same bucket times the gate (1 when the bucket has enough error calls, else 0), so one timeout among
  # 30 calls at night does not open the monitor.
  error_rate_query = var.error_rate_min_error_count == 0 ? local.error_pct_query : <<-EOT
    (
      ${indent(2, trimspace(local.error_pct_query))},
      ${indent(2, trimspace(local.error_count_query))}
      | map is::gte(${var.error_rate_min_error_count})
    )
    | compute error_rate using *
  EOT
}
