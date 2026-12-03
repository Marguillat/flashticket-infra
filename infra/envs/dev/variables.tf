variable "prefix" {
  description = "Préfixe des noms de ressources"
  type        = string
}

variable "aws_region" {
  type = string
}

variable "localstack_endpoint" {
  description = "Point d'entrée LocalStack commun à tous les services"
  type        = string
}

variable "aws_access_key" {
  description = "Identifiant factice LocalStack"
  type        = string
}

variable "aws_secret_key" {
  description = "Secret factice LocalStack"
  type        = string
  sensitive   = true
}

variable "tags" {
  description = "Étiquettes appliquées à toutes les ressources"
  type        = map(string)
  default     = {}
}

variable "create_order_zip_path" {
  type = string
}

variable "process_order_zip_path" {
  type = string
}
