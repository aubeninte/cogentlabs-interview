aws_region  = "ap-northeast-1"
environment = "prod"

# Replace with your target VPC and private subnets across 3 AZs
vpc_id = "vpc-0123456789abcdef0"
subnet_ids = [
  "subnet-0123456789abcdef1",
  "subnet-0123456789abcdef2",
  "subnet-0123456789abcdef3"
]

cluster_version                = "1.36"
cluster_endpoint_public_access = false # Private-only API access in prod (via VPN/bastion)
node_min_size                  = 3
node_max_size                  = 6
node_desired_size              = 3
node_instance_types            = ["m5.xlarge"]