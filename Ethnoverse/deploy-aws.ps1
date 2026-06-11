<#
.SYNOPSIS
Automates the provisioning of an AWS EC2 instance and deployment of the Ethnoverse project.

.DESCRIPTION
This script will:
1. Find the latest Ubuntu 22.04 AMI.
2. Create a security group allowing ports 22 and 80.
3. Launch a t3.small EC2 instance.
4. Wait for it to boot and become SSH-accessible.
5. Compress the local Ethnoverse code (ignoring large/unnecessary folders).
6. Upload the code via SCP.
7. Execute the deployment script on the instance via SSH.

.PARAMETER KeyName
The name of your existing AWS SSH Key Pair (e.g., "my-aws-key").

#>
param()

$ErrorActionPreference = "Stop"
$Region = "us-east-1"
$InstanceType = "t3.small"
$SecurityGroupName = "ethnoverse-sg"
$KeyName = "ethnoverse-key"
$KeyPath = "$PWD\$KeyName.pem"

Write-Host "===============================================" -ForegroundColor Cyan
Write-Host " Starting Ethnoverse AWS Deployment Automation " -ForegroundColor Cyan
Write-Host "===============================================" -ForegroundColor Cyan

# 0. Set up SSH Key Pair automatically
Write-Host "`n[0/7] Checking SSH Key Pair..."
if (-not (Test-Path $KeyPath)) {
    Write-Host "No local $KeyName.pem found. Attempting to create a new Key Pair in AWS..."
    # Delete it in AWS if it already exists there but we don't have the file locally
    aws ec2 delete-key-pair --key-name $KeyName --region $Region 2>$null
    
    # Create the key pair and save the file
    $KeyData = aws ec2 create-key-pair --key-name $KeyName --key-type rsa --query "KeyMaterial" --output text --region $Region
    $KeyData | Out-File -FilePath $KeyPath -Encoding ascii
    
    # Secure the file (Windows requires specific permissions for SSH keys)
    icacls.exe $KeyPath /inheritance:r | Out-Null
    icacls.exe $KeyPath /grant:r "$($env:USERNAME):(R)" | Out-Null
    Write-Host "Successfully generated new SSH Key Pair: $KeyPath" -ForegroundColor Green
} else {
    Write-Host "Using existing local Key Pair: $KeyPath" -ForegroundColor Green
}

# 1. Fetch Latest Ubuntu 22.04 AMI
Write-Host "`n[1/7] Fetching latest Ubuntu 22.04 AMI in $Region..."
$AmiId = (aws ssm get-parameters --names /aws/service/canonical/ubuntu/server/22.04/stable/current/amd64/hvm/ebs-gp2/ami-id --region $Region --query "Parameters[0].Value" --output text)
Write-Host "Found AMI: $AmiId" -ForegroundColor Green

# 2. Create Security Group
Write-Host "`n[2/7] Setting up Security Group ($SecurityGroupName)..."
$OldErrAction = $ErrorActionPreference
$ErrorActionPreference = "Continue"
$SgExists = aws ec2 describe-security-groups --group-names $SecurityGroupName --region $Region 2>$null
$ErrorActionPreference = $OldErrAction

if ([string]::IsNullOrWhiteSpace($SgExists)) {
    Write-Host "Creating new Security Group..."
    $SgId = (aws ec2 create-security-group --group-name $SecurityGroupName --description "Security group for Ethnoverse" --region $Region --query "GroupId" --output text)
    
    # Allow SSH (22) and HTTP (80)
    aws ec2 authorize-security-group-ingress --group-id $SgId --protocol tcp --port 22 --cidr 0.0.0.0/0 --region $Region | Out-Null
    aws ec2 authorize-security-group-ingress --group-id $SgId --protocol tcp --port 80 --cidr 0.0.0.0/0 --region $Region | Out-Null
    Write-Host "Security group created with ID: $SgId" -ForegroundColor Green
} else {
    Write-Host "Security Group already exists." -ForegroundColor Yellow
    $SgId = ($SgExists | ConvertFrom-Json).SecurityGroups[0].GroupId
}

# 3. Launch or Find EC2 Instance
Write-Host "`n[3/7] Checking for existing EC2 Instance..."
$ExistingInstance = aws ec2 describe-instances --filters "Name=tag:Name,Values=Ethnoverse-Server" "Name=instance-state-name,Values=running,pending" --region $Region --query "Reservations[0].Instances[0]" | ConvertFrom-Json

if ($null -ne $ExistingInstance) {
    $InstanceId = $ExistingInstance.InstanceId
    Write-Host "Found existing instance: $InstanceId. Reusing it to save costs!" -ForegroundColor Yellow
} else {
    Write-Host "No running instance found. Launching new EC2 Instance ($InstanceType)..."
    $InstanceData = aws ec2 run-instances `
        --image-id $AmiId `
        --count 1 `
        --instance-type $InstanceType `
        --key-name $KeyName `
        --security-group-ids $SgId `
        --block-device-mappings "DeviceName=/dev/sda1,Ebs={VolumeSize=20,VolumeType=gp3}" `
        --tag-specifications "ResourceType=instance,Tags=[{Key=Name,Value=Ethnoverse-Server}]" `
        --region $Region | ConvertFrom-Json

    $InstanceId = $InstanceData.Instances[0].InstanceId
    Write-Host "Instance launched with ID: $InstanceId" -ForegroundColor Green
}

# Wait for Public IP
Write-Host "Waiting for instance to get a Public IP..."
Start-Sleep -Seconds 10
$PublicIp = (aws ec2 describe-instances --instance-ids $InstanceId --region $Region --query "Reservations[0].Instances[0].PublicIpAddress" --output text)
Write-Host "Instance Public IP: $PublicIp" -ForegroundColor Green

# 4. Wait for SSH to become available
Write-Host "`n[4/7] Waiting for instance to fully boot and SSH to become available..."
aws ec2 wait instance-status-ok --instance-ids $InstanceId --region $Region
Write-Host "Instance is fully running!" -ForegroundColor Green
# Give SSH service a few more seconds to start accepting connections
Start-Sleep -Seconds 15



# 5. Compress the Project
Write-Host "`n[5/7] Zipping project files (ignoring node_modules, .git, etc.)..."
if (Test-Path "ethnoverse.tar.gz") { Remove-Item "ethnoverse.tar.gz" }
# We use tar to compress everything except heavy/unnecessary folders
tar --exclude="node_modules" --exclude=".git" --exclude="__pycache__" --exclude=".cache" --exclude="*.tar" --exclude="*.tar.gz" -czf ethnoverse.tar.gz .
Write-Host "Project compressed successfully." -ForegroundColor Green

# 6. Upload via SCP
Write-Host "`n[6/7] Uploading project to EC2 instance..."
# Disable StrictHostKeyChecking to bypass the initial Yes/No prompt
ssh -i "$KeyPath" -o StrictHostKeyChecking=no ubuntu@${PublicIp} "mkdir -p ~/Ethnoverse"

Write-Host "Uploading project archive..."
scp -i "$KeyPath" -o StrictHostKeyChecking=no ethnoverse.tar.gz deploy-ec2.sh ubuntu@${PublicIp}:/home/ubuntu/Ethnoverse/
Write-Host "Upload complete." -ForegroundColor Green

# 7. Execute Deployment Script
Write-Host "`n[7/7] Executing deployment on EC2..."
$RemoteCommands = @"
cd ~/Ethnoverse
rm -rf backend frontend-app
tar -xzf ethnoverse.tar.gz
chmod +x deploy-ec2.sh
./deploy-ec2.sh
"@

ssh -i "$KeyPath" -o StrictHostKeyChecking=no ubuntu@${PublicIp} "$RemoteCommands"

Write-Host "===============================================" -ForegroundColor Cyan
Write-Host " AWS DEPLOYMENT COMPLETED AUTOMATICALLY! " -ForegroundColor Cyan
Write-Host " Application URL: http://$PublicIp" -ForegroundColor Cyan
Write-Host " SSH Command: ssh -i `"$KeyPath`" ubuntu@$PublicIp" -ForegroundColor Cyan
Write-Host "===============================================" -ForegroundColor Cyan
