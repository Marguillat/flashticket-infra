module "network" {
  source = "../../modules/network"

  prefix = var.prefix
}

module "messaging" {
  source = "../../modules/messaging"

  prefix = var.prefix
}

# Le module des fonctions reçoit les sorties du module messaging.
module "functions" {
  source = "../../modules/functions"

  prefix = var.prefix

  orders_queue_arn = module.messaging.orders_queue_arn
  orders_queue_url = module.messaging.orders_queue_url
  orders_table_arn = module.messaging.orders_table_arn

  orders_table_name      = module.messaging.orders_table_name
  idempotency_table_name = module.messaging.idempotency_table_name
  idempotency_table_arn  = module.messaging.idempotency_table_arn
  sales_stream_name      = module.messaging.sales_stream_name
  sales_stream_arn       = module.messaging.sales_stream_arn

  create_order_zip_path  = var.create_order_zip_path
  process_order_zip_path = var.process_order_zip_path
}
