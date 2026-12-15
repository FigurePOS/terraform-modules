# axiom-monitor-http-client

Axiom-native twin of `grafana-alert-http-client`. Same MPL on `fgr.http.client.request`.

Creates error-rate (%) and latency (seconds) monitors for one remote client in one env. Always filters OTEL `service.name`. Pass remote identity via `filters` — attribute `service` is the gateway/client id, not `service.name`.

Latency: metric is recorded in **ms**; the query divides by 1000 so `latency_target` is in **seconds**.

Slack is `/axiom/platform_warnings_notifier_id`.

## Usage (payments gateways)

```hcl
locals {
  payment_gateway_clients = var.env == "production" ? {
    CardPointe  = "CardPointe"
    TSYS        = "TSYS"
    Converge    = "Converge"
    SeamlessPay = "SeamlessPay"
  } : {}
}

module "axiom_monitor_payment_gateway" {
  source   = "github.com/FigurePOS/terraform-modules//axiom-monitor-http-client?ref=<tag>"
  for_each = local.payment_gateway_clients

  env          = var.env
  service_name = var.service_name

  name = "${each.value} gateway"
  filters = {
    type    = "payment_gateway"
    service = each.key
  }

  error_rate_target = 1
  latency_target    = 5
}
```

Needs the Axiom provider in the service root (`api_token`). Eval every 2m (`interval_minutes`) over a 15m lookback (`range_minutes`, default 15). Fires after 2 consecutive evals.

- Error rate: `100 * error calls / all calls` in a clock-aligned bucket of `range_minutes - 5` (10m at default). Calls are counted from the histogram (`interpolate_delta_histogram(count)`), not with `map rate`: on a histogram that is the rate of summed milliseconds, so a 10s timeout would count like 40 fast calls. A range with no error calls at all returns no data. The bucket needs at least `error_rate_min_error_count` error calls (default 3, 0 disables); below that the query returns 0, so one timeout among 30 night calls does not page.
- Latency: clock-aligned average of 1m p95s over the same bucket (Datadog `avg(last_10m):p95`). Calls of `error_status_class` are left out, so a client timeout shows up in the error rate only, not in both monitors.
