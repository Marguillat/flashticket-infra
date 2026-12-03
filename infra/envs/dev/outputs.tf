# ---------- network ----------
output "vpc_id" {
  value = module.network.vpc_id
}

output "subnet_ids" {
  value = module.network.subnet_ids
}

# ---------- messaging ----------
output "orders_queue_arn" {
  value = module.messaging.orders_queue_arn
}

output "orders_queue_url" {
  value = module.messaging.orders_queue_url
}

output "dlq_arn" {
  value = module.messaging.dlq_arn
}

output "orders_table_name" {
  value = module.messaging.orders_table_name
}

output "idempotency_table_name" {
  value = module.messaging.idempotency_table_name
}

output "sales_stream_arn" {
  value = module.messaging.sales_stream_arn
}

# ---------- functions ----------
output "create_order_url" {
  value = module.functions.create_order_url
}

output "create_order_function_arn" {
  value = module.functions.create_order_function_arn
}

output "process_order_function_arn" {
  value = module.functions.process_order_function_arn
}

output "create_order_role_arn" {
  value = module.functions.create_order_role_arn
}

output "process_order_role_arn" {
  value = module.functions.process_order_role_arn
}
