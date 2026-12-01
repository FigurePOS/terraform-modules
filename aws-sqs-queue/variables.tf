variable "cloudwatch_evaluation_periods" {
  type        = number
  description = "The number of consecutive evaluation periods that must breach before CloudWatch alarms."
  default     = 5
}

variable "cloudwatch_period_seconds" {
  type        = number
  description = "The period in seconds for CloudWatch metric evaluation."
  default     = 60
}

variable "deduplication_scope" {
  type        = string
  description = "The scope of the deduplication for the messages in the queue."
  default     = "queue"
}

variable "delay_seconds" {
  type        = number
  description = "The time in seconds that the delivery of all messages in the queue will be delayed."
  default     = 0
}

variable "alarm_mute_windows" {
  type = map(object({
    expression = string
    duration   = string
  }))
  description = "Recurring windows that mute the main queue alarms (count warning, count critical, age), keyed by a short name. expression is a CloudWatch mute rule cron in UTC, e.g. cron(0 8 * * *); duration is ISO 8601, e.g. PT20M. An alarm still in ALARM when the window ends notifies then. DLQ alarms are never muted."
  default     = {}

  validation {
    condition     = alltrue([for w in values(var.alarm_mute_windows) : startswith(w.expression, "cron(") && can(regex("^P", w.duration))])
    error_message = "Each window needs expression cron(...) and an ISO 8601 duration such as PT20M."
  }
}

variable "dlq_messages_count_threshold" {
  type        = number
  description = "Visible DLQ messages that, held for dlq_renotify_interval_minutes, trigger the Grafana reminder."
  default     = 50
}

variable "dlq_messages_growth_threshold" {
  type        = number
  description = "Messages the DLQ (visible plus in flight) must grow by within 5 minutes to trigger the Slack warning."
  default     = 5
}

variable "dlq_messages_increase_threshold" {
  type        = number
  description = "The rate of increase in dead letter queue messages per second to trigger an alert."
  default     = 20
}

variable "dlq_name" {
  type        = string
  description = "The name of the dead letter queue."
  default     = null
}

variable "dlq_renotify_interval_minutes" {
  type        = number
  description = "Minutes the DLQ must stay above threshold before Grafana sends the first reminder (Grafana `for`). Slack re-notify uses monitoring policy matchers destination=slack-platform-warnings and repeat=24h."
  default     = 24 * 60
}

variable "grafana_folder_uid" {
  type        = string
  default     = "general"
  description = "Grafana folder UID for the DLQ reminder rule group. Default is the built-in General folder."
}

variable "env" {
  type        = string
  description = "The environment the queues are for."
}

variable "fifo_queue" {
  type        = bool
  description = "Whether the queue is FIFO."
  default     = false
}

variable "fifo_throughput_limit" {
  type        = string
  description = "The throughput limit for the FIFO queue."
  default     = "perQueue"
}

variable "message_retention_seconds" {
  type        = number
  description = "The number of seconds Amazon SQS retains a message."
  default     = 1209600
}

variable "message_retention_seconds_ddl" {
  type        = number
  description = "The number of seconds Amazon SQS retains a message in the dead-letter queue."
  default     = 1209600
}

variable "queue_message_age_threshold_seconds" {
  type        = number
  description = "The maximum acceptable age in seconds for the oldest message in the main queue before alarming."
  default     = 900
}

variable "queue_messages_count_critical_threshold" {
  type        = number
  description = "Critical threshold for number of messages in the main queue; pages on-call in production."
  default     = 100
}

variable "queue_messages_count_warning_threshold" {
  type        = number
  description = "Warning threshold for number of messages in the main queue; notifies Slack only."
  default     = 25
}

variable "queue_name" {
  type        = string
  description = "The name of the queue."
}

variable "redrive_policy_count" {
  type        = number
  description = "The number of times a message is delivered to the source queue before being moved to the dead-letter queue."
  default     = 3
}

variable "service_name" {
  type        = string
  description = "The name of the service the queues are for."
}

variable "tags" {
  type        = map(string)
  description = "Tags to apply to all AWS resources in this module."
  default     = {}
}
