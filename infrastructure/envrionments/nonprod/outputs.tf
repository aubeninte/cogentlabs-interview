output "cluster_name" {
  value = module.eks_cluster.cluster_name
}

output "cluster_endpoint" {
  value = module.eks_cluster.cluster_endpoint
}

output "thumbnails_bucket_name" {
  value = module.thumbnails_bucket.bucket_name
}