# My variables
variable "instance_type" {
  type    = string
  default = "t3.micro"
}

# S3 bucket for Jenkins artifacts
resource "random_id" "random_suffix" {
  byte_length = 4
}

resource "aws_s3_bucket" "jenkins-artifacts" {
  bucket = "jenkins-artifacts-${random_id.random_suffix.hex}"
}

# IAM role for EC2 instance
resource "aws_iam_role" "jenkins-s3-role" {
  name = "jenkins-s3-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action = "sts:AssumeRole"
        Effect = "Allow"
        Principal = {
          Service = "ec2.amazonaws.com"
        }
      }
    ]
  })
}

# IAM instance profile for EC2 instance
resource "aws_iam_instance_profile" "jenkins-s3-instance-profile" {
  name = "jenkins-s3-instance-profile"
  role = aws_iam_role.jenkins-s3-role.name
}

# IAM policy for S3 access
resource "aws_iam_policy" "jenkins-s3-policy" {
  name        = "jenkins-s3-policy"
  policy      = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid = "S3Access"
        Effect = "Allow"
        Action = [
          "s3:GetObject",
          "s3:PutObject"
        ]
        Resource = [
          "${aws_s3_bucket.jenkins-artifacts.arn}/*",
          "${aws_s3_bucket.jenkins-artifacts.arn}"
        ]
      }
    ]
  })
}

# Attaches IAM policy to IAM role
resource "aws_iam_role_policy_attachment" "jenkins-s3-policy-attachment" {
  policy_arn = aws_iam_policy.jenkins-s3-policy.arn
  role       = aws_iam_role.jenkins-s3-role.name
}

# # Defines ACL for S3 bucket
# resource "aws_s3_bucket_acl" "jenkins-artifacts-acl" {
#   bucket = aws_s3_bucket.jenkins-artifacts.id

#   # Sets bucket ACL to private
#   acl = "private"
# }

resource "aws_s3_bucket_ownership_controls" "jenkins_ownership" {
  bucket = aws_s3_bucket.jenkins-artifacts.id

  rule {
    object_ownership = "BucketOwnerEnforced"
  }
}

# Defines EC2 instance running Jenkins
resource "aws_instance" "jenkins" {
  ami           = "ami-008363bb6918a3baa"
  instance_type = var.instance_type
  key_name      = "sree-aws"
  subnet_id     = "subnet-0b4d3764ddb898c12" 
  associate_public_ip_address = true  

  user_data = <<-EOF
    #!/bin/bash
    set -e

    # -----------------------------
    # 1. System update
    # -----------------------------
    apt update -y
    apt install -y wget curl unzip gnupg2 openjdk-17-jdk

    # -----------------------------
    # 2. Install AWS CLI v2
    # -----------------------------
    cd /tmp
    curl "https://awscli.amazonaws.com/awscli-exe-linux-x86_64.zip" -o "awscliv2.zip"
    unzip awscliv2.zip
    ./aws/install
    aws --version

    # -----------------------------
    # 3. Add Jenkins GPG key + repo
    # -----------------------------
    mkdir -p /usr/share/keyrings
    wget -O /usr/share/keyrings/jenkins-keyring.asc https://pkg.jenkins.io/debian-stable/jenkins.io-2023.key

    echo deb [signed-by=/usr/share/keyrings/jenkins-keyring.asc] https://pkg.jenkins.io/debian-stable binary/ \
      | tee /etc/apt/sources.list.d/jenkins.list > /dev/null

    # -----------------------------
    # 4. Install Jenkins
    # -----------------------------
    apt update -y
    apt install -y jenkins

    # -----------------------------
    # 5. Enable + start Jenkins
    # -----------------------------
    systemctl enable jenkins
    systemctl start jenkins

    # Double-check service
    systemctl status jenkins || systemctl restart jenkins
  EOF
 

  # Assigns IAM role to EC2 instance
  iam_instance_profile = aws_iam_instance_profile.jenkins-s3-instance-profile.id

  # Assigns security group to EC2 instance allowing traffic on port 22 and 8080
  vpc_security_group_ids = [aws_security_group.jenkins-sg.id]

  # Tag EC2
  tags = {
    Name = "jenkins-instance"
  }
}

# Defines security group allowing traffic on port 22 and 8080
resource "aws_security_group" "jenkins-sg" {
  name_prefix = "jenkins-sg"
  vpc_id      = "vpc-0fac6abc50ea8641a"

  ingress {
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }
  
  ingress {
    from_port   = 8080
    to_port     = 8080
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  ingress {
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }
}
