terraform {
  required_version = ">= 1.6"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }

  # The state path is set at init time (see lib.sh): it lives outside the repo, which is public,
  # and outside any worktree, which may be removed.
  backend "local" {}
}

provider "aws" {
  profile = var.aws_profile
  region  = var.region

  default_tags {
    tags = merge(var.extra_tags, {
      owner  = var.owner
      expiry = var.expiry
    })
  }
}
