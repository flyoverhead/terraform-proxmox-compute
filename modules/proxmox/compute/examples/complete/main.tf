module "compute" {
  source = "../.."

  config_file = "${path.module}/terraform.yml"
}
