# ==========================================
# S3 - File Storage
# ==========================================

resource "aws_s3_bucket" "uploads" {
  bucket = "commerce-uploads"
}

# ==========================================
# SQS - Existing Orders Queue
# ==========================================

resource "aws_sqs_queue" "orders" {
  name = "commerce-orders"
}

# ==========================================
# SQS - Dead Letter Queue
# ==========================================

resource "aws_sqs_queue" "order_notifications_dlq" {
  name = "order-notifications-dlq"

  message_retention_seconds = 1209600 # 14 ngày
}

# ==========================================
# SQS - Main Notification Queue
# ==========================================

resource "aws_sqs_queue" "order_notifications" {
  name = "order-notifications"

  visibility_timeout_seconds = 60
  message_retention_seconds  = 345600
  receive_wait_time_seconds  = 20

  redrive_policy = jsonencode({
    deadLetterTargetArn = aws_sqs_queue.order_notifications_dlq.arn
    maxReceiveCount     = 3
  })
}
