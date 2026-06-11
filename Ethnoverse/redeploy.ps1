<#
.SYNOPSIS
Quick redeploy script - only uploads changed code to the existing EC2 instance.
Does NOT re-provision the server or re-upload database backups.
Run this for any code change after the first full deployment.
#>

$ErrorActionPreference = "Stop"
$Region = "us-east-1"
$KeyName = "ethnoverse-key"
$KeyPath = "$PSScriptRoot\$KeyName.pem"

Write-Host "===============================================" -ForegroundColor Cyan
Write-Host "   Ethnoverse Quick Code Redeploy              " -ForegroundColor Cyan
Write-Host "===============================================" -ForegroundColor Cyan

# 1. Find the running EC2 instance
Write-Host "`n[1/4] Finding running EC2 instance..."
$Instance = aws ec2 describe-instances `
    --filters "Name=tag:Name,Values=Ethnoverse-Server" "Name=instance-state-name,Values=running" `
    --region $Region `
    --query "Reservations[0].Instances[0]" | ConvertFrom-Json

if ($null -eq $Instance -or $Instance -eq "null") {
    Write-Host "ERROR: No running Ethnoverse-Server instance found in $Region." -ForegroundColor Red
    Write-Host "Please run deploy-aws.ps1 first for a full deployment." -ForegroundColor Yellow
    exit 1
}

$PublicIp = $Instance.PublicIpAddress
Write-Host "Found instance at IP: $PublicIp" -ForegroundColor Green

# 2. Zip only the code (excluding node_modules, db files, keys, etc.)
Write-Host "`n[2/4] Zipping latest code (fast, no node_modules)..."
$ZipPath = "$PSScriptRoot\ethnoverse-code.tar.gz"
if (Test-Path $ZipPath) { Remove-Item $ZipPath }

Push-Location $PSScriptRoot
tar --exclude="./node_modules" `
    --exclude="./.git" `
    --exclude="./frontend-app/node_modules" `
    --exclude="./__pycache__" `
    --exclude="./.cache" `
    --exclude="./auth_db_data.tar" `
    --exclude="./neo4j_data.tar" `
    --exclude="./chroma_data.tar" `
    --exclude="./ethnoverse.tar.gz" `
    --exclude="./ethnoverse-code.tar.gz" `
    --exclude="./*.pem" `
    -czf $ZipPath .
Pop-Location

Write-Host "Code zipped successfully." -ForegroundColor Green

# 3. Upload ONLY the new zip
Write-Host "`n[3/4] Uploading new code to EC2..."
scp -i "$KeyPath" -o StrictHostKeyChecking=no "$ZipPath" ubuntu@${PublicIp}:/home/ubuntu/Ethnoverse/ethnoverse-code.tar.gz
Write-Host "Upload complete." -ForegroundColor Green

# 4. Unpack and restart only the containers (no DB restore)
Write-Host "`n[4/4] Applying changes and restarting containers on EC2..."
$RemoteCommands = @"
cd ~/Ethnoverse
rm -rf backend frontend-app
tar -xzf ethnoverse-code.tar.gz
cd backend
sudo docker compose -f docker-compose.prod.yml down
sudo docker compose -f docker-compose.prod.yml up --build -d
"@

ssh -i "$KeyPath" -o StrictHostKeyChecking=no ubuntu@${PublicIp} "$RemoteCommands"

Write-Host ""
Write-Host "===============================================" -ForegroundColor Green
Write-Host " Redeploy Complete!                            " -ForegroundColor Green
Write-Host " Application URL: http://$PublicIp            " -ForegroundColor Green
Write-Host "===============================================" -ForegroundColor Green
