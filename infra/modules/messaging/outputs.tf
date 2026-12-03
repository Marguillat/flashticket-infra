output "orders_queue_arn" {
  value = aws_sqs_queue.orders.arn
}

output "orders_queue_url" {
  value = aws_sqs_queue.orders.url
}

output "dlq_arn" {
  value = aws_sqs_queue.dlq.arn
}

output "orders_table_name" {
  value = aws_dynamodb_table.orders.name
}

output "orders_table_arn" {
  value = aws_dynamodb_table.orders.arn
}

output "idempotency_table_name" {
  value = aws_dynamodb_table.idempotency.name
}

output "idempotency_table_arn" {
  value = aws_dynamodb_table.idempotency.arn
}

output "sales_stream_arn" {
  value = aws_kinesis_stream.sales.arn
}

output "sales_stream_name" {
  value = aws_kinesis_stream.sales.name
}
