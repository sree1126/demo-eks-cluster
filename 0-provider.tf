# Configure the AWS Provider
provider "aws" {
  region = var.main_region
}

terraform {
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.99.1"
    }
  }
}