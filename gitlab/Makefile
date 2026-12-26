# Manage the GitLab Terraform root.
#   make init
#   make plan
#   make apply
#   make encrypt-all
#   make decrypt-all
#   make cleanup

.PHONY: help init plan apply

help:
	@echo "targets: init plan apply encrypt-all decrypt-all cleanup"

init:
	terraform init

plan:
	terraform plan

apply:
	terraform apply

BINARY := \
	terraform.tfvars terraform.tfvars.enc \
	terraform.tfstate terraform.tfstate.enc \
	terraform.tfstate.backup terraform.tfstate.backup.enc \
	generated/dev.env generated/dev.env.enc \
	generated/product-owner.env generated/product-owner.env.enc \
	generated/qa.env generated/qa.env.enc \
	generated/tech-lead.env generated/tech-lead.env.enc

include ../shared/Makefile
