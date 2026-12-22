terraform {
  required_version = ">= 1.7" # removed block

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.71.0"
    }
    buildkit = {
      source  = "cruxstack/buildkit"
      version = ">= 0.0.2"
    }
  }
}
