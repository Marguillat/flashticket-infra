# bootstrap.sh (jour 2) : files SQS, tables DynamoDB, flux Kinesis

resource "aws_sqs_queue" "dlq" {
  name = "${var.prefix}-orders-dlq"
}

resource "aws_sqs_queue" "orders" {
  name                       = "${var.prefix}-orders"
  visibility_timeout_seconds = var.visibility_timeout

  redrive_policy = jsonencode({
    deadLetterTargetArn = aws_sqs_queue.dlq.arn
    maxReceiveCount     = var.max_receive_count
  })
}

resource "aws_dynamodb_table" "orders" {
  name         = "${var.prefix}-orders"
  billing_mode = var.billing_mode
  hash_key     = var.orders_hash_key

  attribute {
    name = var.orders_hash_key
    type = "S"
  }
}

resource "aws_dynamodb_table" "idempotency" {
  name         = "${var.prefix}-idempotency"
  billing_mode = var.billing_mode
  hash_key     = var.idempotency_hash_key

  attribute {
    name = var.idempotency_hash_key
    type = "S"
  }

  ttl {
    enabled        = true
    attribute_name = var.idempotency_ttl_attribute
  }
}

resource "aws_kinesis_stream" "sales" {
  name        = "${var.prefix}-sales"
  shard_count = var.sales_shard_count

  # LocalStack 3.8 ne conserve pas les étiquettes de cette ressource :
  # sans ceci, chaque plan afficherait une fausse dérive sur tags_all.
  lifecycle {
    ignore_changes = [tags, tags_all]
  }
}
