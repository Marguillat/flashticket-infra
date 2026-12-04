# bootstrap.sh : les deux fonctions, l'URL de create-order et le lien file -> process-order.
# Les zips sont construits hors Terraform (npm run package / zip handler.py).

resource "aws_lambda_function" "create_order" {
  function_name    = "${var.prefix}-create-order"
  runtime          = var.create_order_runtime
  handler          = var.create_order_handler
  role             = aws_iam_role.create_order.arn
  filename         = var.create_order_zip_path
  source_code_hash = filebase64sha256(var.create_order_zip_path)
  memory_size      = var.create_order_memory_size
  timeout          = var.lambda_timeout

  environment {
    variables = {
      QUEUE_URL = var.orders_queue_url
    }
  }

  depends_on = [aws_cloudwatch_log_group.create_order]
}

resource "aws_cloudwatch_log_group" "create_order" {
  name              = "/aws/lambda/${var.prefix}-create-order"
  retention_in_days = var.log_retention_days
}

resource "aws_lambda_function_url" "create_order" {
  function_name      = aws_lambda_function.create_order.function_name
  authorization_type = var.create_order_url_auth_type
}

resource "aws_lambda_function" "process_order" {
  function_name    = "${var.prefix}-process-order"
  runtime          = var.process_order_runtime
  handler          = var.process_order_handler
  role             = aws_iam_role.process_order.arn
  filename         = var.process_order_zip_path
  source_code_hash = filebase64sha256(var.process_order_zip_path)
  memory_size      = var.process_order_memory_size
  timeout          = var.lambda_timeout

  environment {
    variables = {
      TABLE_ORDERS      = var.orders_table_name
      TABLE_IDEMPOTENCY = var.idempotency_table_name
      STREAM_NAME       = var.sales_stream_name
    }
  }

  depends_on = [aws_cloudwatch_log_group.process_order]
}

resource "aws_cloudwatch_log_group" "process_order" {
  name              = "/aws/lambda/${var.prefix}-process-order"
  retention_in_days = var.log_retention_days
}

resource "aws_lambda_event_source_mapping" "orders_to_process_order" {
  event_source_arn        = var.orders_queue_arn
  function_name           = aws_lambda_function.process_order.arn
  batch_size              = var.batch_size
  function_response_types = ["ReportBatchItemFailures"]

  # La politique doit exister avant que le mapping ne lise la file.
  depends_on = [aws_iam_role_policy.process_order]

  # LocalStack 3.8 ne conserve pas les étiquettes de cette ressource :
  # sans ceci, chaque plan afficherait une fausse dérive sur tags_all.
  lifecycle {
    ignore_changes = [tags, tags_all]
  }
}
