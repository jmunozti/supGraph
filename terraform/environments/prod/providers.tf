provider "aws" {
  region = "us-east-1"

  default_tags {
    tags = {
      Environment = "prod"
      ManagedBy   = "terraform"
      Stack       = "supgraph"
      Compliance  = "soc2"
    }
  }
}
