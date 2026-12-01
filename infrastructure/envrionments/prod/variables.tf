variable "aws_region" {
  type        = string
  description = "Target AWS region"
}

variable "project_name" {
  type        = string
  default     = "thumbnail-generator"
  description = "Project name prefix for resources"
}

variable "environment" {
  type        = string
  description = "Deployment environment (dev or prod)"
}

variable "cluster_version" {
  type        = string
  description = "Kubernetes version for the EKS cluster"
}

variable "vpc_id" {
  type        = string
  description = "Target VPC ID"
}

variable "subnet_ids" {
  type        = list(string)
  description = "Private subnet IDs for EKS control plane and worker nodes"
}

variable "cluster_endpoint_public_access" {
  type        = bool
  description = "Whether the EKS API endpoint is publicly accessible"
}

variable "node_min_size" {
  type        = number
  description = "Minimum worker nodes in the managed node group"
}

variable "node_max_size" {
  type        = number
  description = "Maximum worker nodes in the managed node group"
}

variable "node_desired_size" {
  type        = number
  description = "Initial desired worker nodes in the managed node group"
}

variable "node_instance_types" {
  type        = list(string)
  description = "EC2 instance types for the worker nodes"
}