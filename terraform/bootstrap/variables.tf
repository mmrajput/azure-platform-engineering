variable "subscription_id" {
  description = "Azure subscription ID. Set via TF_VAR_subscription_id in the environment."
  type        = string
}

variable "location" {
  description = "Azure region for the state resource group and storage account."
  type        = string
  default     = "swedencentral"
}

variable "engineer_object_id" {
  description = "Object ID of the engineer applying bootstrap. Granted Storage Blob Data Contributor on each state container."
  type        = string
}
