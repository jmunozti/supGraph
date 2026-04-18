resource "aws_sns_topic" "critical" {
  name              = "${var.name}-critical"
  display_name      = "${var.name} CRITICAL"
  kms_master_key_id = var.kms_key_id
  tags              = merge(var.tags, { Severity = "critical" })
}

resource "aws_sns_topic" "warning" {
  name              = "${var.name}-warning"
  display_name      = "${var.name} WARNING"
  kms_master_key_id = var.kms_key_id
  tags              = merge(var.tags, { Severity = "warning" })
}

resource "aws_sns_topic_subscription" "critical" {
  for_each  = { for idx, s in var.critical_subscriptions : idx => s }
  topic_arn = aws_sns_topic.critical.arn
  protocol  = each.value.protocol
  endpoint  = each.value.endpoint
}

resource "aws_sns_topic_subscription" "warning" {
  for_each  = { for idx, s in var.warning_subscriptions : idx => s }
  topic_arn = aws_sns_topic.warning.arn
  protocol  = each.value.protocol
  endpoint  = each.value.endpoint
}

data "aws_iam_policy_document" "cloudwatch_publish" {
  statement {
    effect    = "Allow"
    actions   = ["sns:Publish"]
    resources = ["*"]
    principals {
      type        = "Service"
      identifiers = ["cloudwatch.amazonaws.com"]
    }
  }
}

resource "aws_sns_topic_policy" "critical" {
  arn    = aws_sns_topic.critical.arn
  policy = data.aws_iam_policy_document.cloudwatch_publish.json
}

resource "aws_sns_topic_policy" "warning" {
  arn    = aws_sns_topic.warning.arn
  policy = data.aws_iam_policy_document.cloudwatch_publish.json
}
