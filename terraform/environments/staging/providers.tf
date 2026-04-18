provider "aws" {
  region = "us-east-1"

  default_tags {
    tags = {
      Environment = "stg"
      ManagedBy   = "terraform"
      Stack       = "supgraph"
    }
  }
}
