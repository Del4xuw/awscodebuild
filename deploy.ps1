# =============================================================================
# Manual Lambda Deployment Script
# =============================================================================
# Use this script to deploy manually without going through CI/CD
# Useful for: emergency fixes, local testing, initial deployment
#
# Usage: .\deploy.ps1 [-FunctionName <name>] [-Region <region>]
# =============================================================================

param(
    [string]$FunctionName = "my-typescript-lambda",
    [string]$Region = "us-east-1"
)

$ErrorActionPreference = "Stop"

Write-Host "=== Manual Lambda Deployment ===" -ForegroundColor Cyan
Write-Host "Function: $FunctionName" -ForegroundColor Yellow
Write-Host "Region: $Region" -ForegroundColor Yellow

# -----------------------------------------------------------------------------
# Step 1: Install dependencies
# -----------------------------------------------------------------------------
Write-Host "`n[1/6] Installing dependencies..." -ForegroundColor Cyan
npm ci
if ($LASTEXITCODE -ne 0) { throw "npm ci failed" }

# -----------------------------------------------------------------------------
# Step 2: Run linting
# -----------------------------------------------------------------------------
Write-Host "`n[2/6] Running linting..." -ForegroundColor Cyan
npm run lint
if ($LASTEXITCODE -ne 0) { throw "Linting failed" }

# -----------------------------------------------------------------------------
# Step 3: Build TypeScript
# -----------------------------------------------------------------------------
Write-Host "`n[3/6] Compiling TypeScript..." -ForegroundColor Cyan
npm run build
if ($LASTEXITCODE -ne 0) { throw "TypeScript compilation failed" }

# -----------------------------------------------------------------------------
# Step 4: Run tests
# -----------------------------------------------------------------------------
Write-Host "`n[4/6] Running tests..." -ForegroundColor Cyan
npm test
if ($LASTEXITCODE -ne 0) { throw "Tests failed" }

# -----------------------------------------------------------------------------
# Step 5: Create deployment package
# -----------------------------------------------------------------------------
Write-Host "`n[5/6] Creating deployment package..." -ForegroundColor Cyan

# Clean up old deployment
if (Test-Path "deployment") { Remove-Item -Recurse -Force "deployment" }
if (Test-Path "lambda-deployment.zip") { Remove-Item -Force "lambda-deployment.zip" }

# Create deployment directory
New-Item -ItemType Directory -Path "deployment" | Out-Null

# Copy compiled files
Copy-Item -Recurse "dist\*" "deployment\"

# Copy package files and install production deps
Copy-Item "package.json", "package-lock.json" "deployment\"
Push-Location "deployment"
npm ci --production --ignore-scripts
Pop-Location

# Create zip (using .NET for Windows compatibility)
Add-Type -Assembly "System.IO.Compression.FileSystem"
[System.IO.Compression.ZipFile]::CreateFromDirectory(
    (Resolve-Path "deployment").Path,
    (Join-Path (Get-Location) "lambda-deployment.zip"),
    [System.IO.Compression.CompressionLevel]::Optimal,
    $false
)

# Show package size
$zipSize = (Get-Item "lambda-deployment.zip").Length
$zipSizeMB = [math]::Round($zipSize / 1MB, 2)
Write-Host "Package size: $zipSizeMB MB" -ForegroundColor Green

if ($zipSize -gt 52428800) {
    throw "Package size ($zipSizeMB MB) exceeds Lambda 50MB limit!"
}

# -----------------------------------------------------------------------------
# Step 6: Deploy to Lambda
# -----------------------------------------------------------------------------
Write-Host "`n[6/6] Deploying to Lambda..." -ForegroundColor Cyan

aws lambda update-function-code `
    --function-name $FunctionName `
    --zip-file "fileb://lambda-deployment.zip" `
    --region $Region `
    --publish

if ($LASTEXITCODE -ne 0) { throw "Lambda deployment failed" }

# Wait for update
Write-Host "Waiting for Lambda to finish updating..." -ForegroundColor Yellow
aws lambda wait function-updated --function-name $FunctionName --region $Region

# Verify deployment
Write-Host "`n=== Deployment Successful ===" -ForegroundColor Green
aws lambda get-function-configuration `
    --function-name $FunctionName `
    --region $Region `
    --query "{FunctionName: FunctionName, Runtime: Runtime, LastModified: LastModified, CodeSize: CodeSize}"

# Clean up
Write-Host "`nCleaning up..." -ForegroundColor Yellow
Remove-Item -Recurse -Force "deployment"
# Optionally keep the zip for debugging: Remove-Item -Force "lambda-deployment.zip"

Write-Host "`nDone! Lambda function '$FunctionName' has been updated." -ForegroundColor Green
