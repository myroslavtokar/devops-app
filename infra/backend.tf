# Remote state in S3 (bucket is created by infra/bootstrap).
#
# Why remote state:
#   - local terraform.tfstate lives on one laptop: lost laptop = lost state;
#   - CI/CD (Session 05–06) must read the same state as you do;
#   - use_lockfile creates a lock object in S3 so two `apply` runs cannot write state at once.
#
# The bucket name contains the AWS account ID, so it is not hardcoded here ("partial configuration").
# It is passed at init time:  terraform init -backend-config=backend.hcl
# See backend.hcl.example.
terraform {
  backend "s3" {
    key          = "devops-app/terraform.tfstate"
    region       = "eu-central-1"
    encrypt      = true
    use_lockfile = true
  }
}
