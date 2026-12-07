# CloudWatch alarms for SQS queues.
# Warning thresholds notify Slack only; critical thresholds also page on-call via Rootly.
# DLQ: CloudWatch alerts when new messages land in the DLQ; Grafana re-notifies after the queue
# has stayed above dlq_messages_count_threshold for dlq_renotify_interval_minutes (default 24h).

# CloudWatch alarm for messages added to the dead letter queue (warning).
# A count threshold flapped on a standing backlog and hid new failures behind it. NumberOfMessagesSent
# does not count redrive moves, so growth is read from the queue depth. In-flight is added so a consumer
# reading the DLQ does not look like a drop and a rise.
# The 5-minute window slides each minute, so a steady trickle near the threshold reads as 7, 5, 4, 3
# and flapped ALARM/OK within minutes. One breach raises it, but it clears only after 30 quiet minutes,
# and it sends no OK message: the failed messages stay in the DLQ, so "stopped growing" is not news.
resource "aws_cloudwatch_metric_alarm" "dlq_messages_count_warning" {
  alarm_name        = "${local.alarm_name_prefix} - DLQ Messages Added Warning"
  alarm_description = "SQS dead letter queue ${aws_sqs_queue.dlq.name} grew by more than ${var.dlq_messages_growth_threshold} messages in ${local.dlq_growth_period_seconds / 60} minutes."

  comparison_operator = "GreaterThanThreshold"
  threshold           = var.dlq_messages_growth_threshold
  evaluation_periods  = 6
  datapoints_to_alarm = 1
  treat_missing_data  = "notBreaching"

  metric_query {
    id          = "visible"
    return_data = false

    metric {
      metric_name = "ApproximateNumberOfMessagesVisible"
      namespace   = "AWS/SQS"
      period      = local.dlq_growth_period_seconds
      stat        = "Maximum"

      dimensions = {
        QueueName = aws_sqs_queue.dlq.name
      }
    }
  }

  metric_query {
    id          = "in_flight"
    return_data = false

    metric {
      metric_name = "ApproximateNumberOfMessagesNotVisible"
      namespace   = "AWS/SQS"
      period      = local.dlq_growth_period_seconds
      stat        = "Maximum"

      dimensions = {
        QueueName = aws_sqs_queue.dlq.name
      }
    }
  }

  metric_query {
    id          = "added"
    return_data = true
    # SQS stops publishing for an empty idle queue, so a missing point is 0 and the first arrival still counts.
    expression = "DIFF(FILL(visible, 0) + FILL(in_flight, 0))"
    label      = "Messages added to the DLQ"
  }

  alarm_actions             = local.alerts_slack_sns_topic_arns
  ok_actions                = []
  insufficient_data_actions = []

  tags = local.tags
}

# CloudWatch alarm for increasing dead letter queue messages (critical)
# Uses metric math to detect rate of increase; RATE() requires >= 2 evaluation periods.
resource "aws_cloudwatch_metric_alarm" "dlq_messages_increasing_critical" {
  alarm_name        = "${local.alarm_name_prefix} - DLQ Messages Increasing Critical"
  alarm_description = "SQS dead letter queue ${aws_sqs_queue.dlq.name} messages are increasing (rate > ${var.dlq_messages_increase_threshold}/s)."

  comparison_operator = "GreaterThanThreshold"
  threshold           = var.dlq_messages_increase_threshold
  evaluation_periods  = max(var.cloudwatch_evaluation_periods, 2)
  datapoints_to_alarm = max(var.cloudwatch_evaluation_periods, 2)
  treat_missing_data  = "notBreaching"

  metric_query {
    id          = "m1"
    return_data = false

    metric {
      metric_name = "ApproximateNumberOfMessagesVisible"
      namespace   = "AWS/SQS"
      period      = var.cloudwatch_period_seconds
      stat        = "Average"

      dimensions = {
        QueueName = aws_sqs_queue.dlq.name
      }
    }
  }

  metric_query {
    id          = "e1"
    return_data = true
    expression  = "RATE(m1)"
    label       = "Message increase rate"
  }

  alarm_actions             = concat(local.alerts_slack_sns_topic_arns, local.alerts_rootly_sns_topic_arns)
  ok_actions                = local.alerts_slack_sns_topic_arns
  insufficient_data_actions = []

  tags = local.tags
}

# CloudWatch alarm for main queue message count (warning)
resource "aws_cloudwatch_metric_alarm" "sqs_messages_count_warning" {
  alarm_name        = "${local.alarm_name_prefix} - Messages Count Warning"
  alarm_description = "SQS queue ${aws_sqs_queue.queue.name} message count exceeded warning threshold (${var.queue_messages_count_warning_threshold})."

  metric_name = "ApproximateNumberOfMessagesVisible"
  namespace   = "AWS/SQS"
  statistic   = "Average"
  period      = var.cloudwatch_period_seconds

  dimensions = {
    QueueName = aws_sqs_queue.queue.name
  }

  comparison_operator = "GreaterThanThreshold"
  threshold           = var.queue_messages_count_warning_threshold
  evaluation_periods  = var.cloudwatch_evaluation_periods
  datapoints_to_alarm = var.cloudwatch_evaluation_periods
  treat_missing_data  = "notBreaching"

  alarm_actions             = local.alerts_slack_sns_topic_arns
  ok_actions                = local.alerts_slack_sns_topic_arns
  insufficient_data_actions = []

  tags = local.tags
}

# CloudWatch alarm for main queue message count (critical)
resource "aws_cloudwatch_metric_alarm" "sqs_messages_count_critical" {
  alarm_name        = "${local.alarm_name_prefix} - Messages Count Critical"
  alarm_description = "SQS queue ${aws_sqs_queue.queue.name} message count exceeded critical threshold (${var.queue_messages_count_critical_threshold})."

  metric_name = "ApproximateNumberOfMessagesVisible"
  namespace   = "AWS/SQS"
  statistic   = "Average"
  period      = var.cloudwatch_period_seconds

  dimensions = {
    QueueName = aws_sqs_queue.queue.name
  }

  comparison_operator = "GreaterThanThreshold"
  threshold           = var.queue_messages_count_critical_threshold
  evaluation_periods  = var.cloudwatch_evaluation_periods
  datapoints_to_alarm = var.cloudwatch_evaluation_periods
  treat_missing_data  = "notBreaching"

  alarm_actions             = concat(local.alerts_slack_sns_topic_arns, local.alerts_rootly_sns_topic_arns)
  ok_actions                = local.alerts_slack_sns_topic_arns
  insufficient_data_actions = []

  tags = local.tags
}

# CloudWatch alarm for main queue oldest message age (warning)
resource "aws_cloudwatch_metric_alarm" "sqs_oldest_message_age_warning" {
  alarm_name        = "${local.alarm_name_prefix} - Messages Age Warning"
  alarm_description = "SQS queue ${aws_sqs_queue.queue.name} oldest message age exceeded warning threshold (${var.queue_message_age_threshold_seconds}s)."

  metric_name = "ApproximateAgeOfOldestMessage"
  namespace   = "AWS/SQS"
  statistic   = "Maximum"
  period      = var.cloudwatch_period_seconds

  dimensions = {
    QueueName = aws_sqs_queue.queue.name
  }

  comparison_operator = "GreaterThanThreshold"
  threshold           = var.queue_message_age_threshold_seconds
  evaluation_periods  = var.cloudwatch_evaluation_periods
  datapoints_to_alarm = var.cloudwatch_evaluation_periods
  treat_missing_data  = "notBreaching"

  alarm_actions             = local.alerts_slack_sns_topic_arns
  ok_actions                = local.alerts_slack_sns_topic_arns
  insufficient_data_actions = []

  tags = local.tags
}

# Known bursts (a daily batch) mute the main queue alarms instead of raising their thresholds.
# The alarms keep evaluating; one still in ALARM when the window ends notifies at that moment.
resource "aws_cloudwatch_alarm_mute_rule" "main_queue" {
  for_each = var.alarm_mute_windows

  name        = "${var.service_name}-${var.queue_name}-${each.key}"
  description = "Mutes ${aws_sqs_queue.queue.name} alarms during ${each.key}"

  rule {
    schedule {
      expression = each.value.expression
      duration   = each.value.duration
    }
  }

  mute_targets {
    alarm_names = [
      aws_cloudwatch_metric_alarm.sqs_messages_count_warning.alarm_name,
      aws_cloudwatch_metric_alarm.sqs_messages_count_critical.alarm_name,
      aws_cloudwatch_metric_alarm.sqs_oldest_message_age_warning.alarm_name,
    ]
  }

  tags = local.tags
}
