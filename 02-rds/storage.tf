# S3 (= GCS 버킷): 이름은 자동 생성, destroy 때 파일까지 삭제
resource "aws_s3_bucket" "lab" {
  bucket_prefix = "${local.name}-"
  force_destroy = true
}

resource "aws_s3_object" "hello" {
  bucket       = aws_s3_bucket.lab.id
  key          = "hello.txt"
  content      = "hello from s3\n"
  content_type = "text/plain"
}
