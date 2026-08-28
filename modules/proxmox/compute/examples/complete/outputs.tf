output "virtual_machines" {
  description = "Provisioned virtual machines."
  value       = module.compute.virtual_machines
}

output "containers" {
  description = "Provisioned containers."
  value       = module.compute.containers
}
