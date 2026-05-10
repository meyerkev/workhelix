.PHONY: test terraform-test

test: terraform-test

terraform-test:
	terraform -chdir=tenant-isolation init -backend=false
	terraform -chdir=tenant-isolation test
