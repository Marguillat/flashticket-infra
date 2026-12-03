output "create_order_url" {
  description = "URL publique de create-order (TARGET_URL de la sonde orders-probe)"
  value       = aws_lambda_function_url.create_order.function_url
}

output "create_order_function_arn" {
  value = aws_lambda_function.create_order.arn
}

output "process_order_function_arn" {
  value = aws_lambda_function.process_order.arn
}

output "create_order_role_arn" {
  value = aws_iam_role.create_order.arn
}

output "process_order_role_arn" {
  value = aws_iam_role.process_order.arn
}
