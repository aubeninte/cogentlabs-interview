aws_region  = "ap-northeast-1"
environment = "nonprod"

# Replace with your target VPC and private subnets
vpc_id = "vpc-0123456789abcdef0"
subnet_ids = [
  "subnet-0123456789abcdef1",
  "subnet-0123456789abcdef2"
]

cluster_version                = "1.37"
cluster_endpoint_public_access = true # Convenient for nonprod; lock down with public_access_cidrs in real setups
node_min_size                  = 1
node_max_size                  = 3
node_desired_size              = 2
node_instance_types            = ["t3.medium"]