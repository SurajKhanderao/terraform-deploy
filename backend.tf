terraform {
  required_version = ">= 1.14.0"

  backend "s3" {
    bucket       = "terraform-state-3-tier-sgk"
    key          = "dev/terraform.tfstate"
    region       = "eu-west-1"
    encrypt      = true
    use_lockfile = true

  }
}
