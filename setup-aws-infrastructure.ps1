# =============================================================================
# AWS Infrastructure Setup Script for Lambda CI/CD
# =============================================================================
# Prerequisites: 
#   - AWS CLI installed and configured with appropriate permissions
#   - PowerShell 5.1 or later
# 
# Usage: .\setup-aws-infrastructure.ps1
# =============================================================================

# Stop on first error
$ErrorActionPreference = "Stop"

# -----------------------------------------------------------------------------
# CONFIGURATION - MODIFY THESE VALUES
# -----------------------------------------------------------------------------
$AWS_REGION = "us-east-1"
$PROJECT_NAME = "my-typescript-lambda"
$GITHUB_OWNER = "Del4xuw"        # Your GitHub username or org
$GITHUB_REPO = "awscodebuild"               # Repository name (not full URL)
$GITHUB_BRANCH = "main"
$ARTIFACTS_BUCKET = "my-lambda-artifacts-bucket"
$NOTIFICATION_EMAIL = "kevintorrrez@gmail.com"

# Derived names
$CODEBUILD_PROJECT = "$PROJECT_NAME-build"
$CODEBUILD_ROLE = "$PROJECT_NAME-codebuild-role"
$LAMBDA_ROLE = "$PROJECT_NAME-lambda-role"
$SNS_TOPIC = "codebuild-notifications"

# -----------------------------------------------------------------------------
# Get AWS Account ID
# -----------------------------------------------------------------------------
Write-Host "=== Getting AWS Account Information ===" -ForegroundColor Cyan
$AWS_ACCOUNT_ID = aws sts get-caller-identity --query Account --output text
if (-not $AWS_ACCOUNT_ID) {
    Write-Error "Failed to get AWS Account ID. Ensure AWS CLI is configured."
    exit 1
}
Write-Host "AWS Account ID: $AWS_ACCOUNT_ID" -ForegroundColor Green
Write-Host "AWS Region: $AWS_REGION" -ForegroundColor Green

# -----------------------------------------------------------------------------
# STEP 1: Create S3 Bucket for Artifacts and Cache
# -----------------------------------------------------------------------------
Write-Host "`n=== Step 1: Creating S3 Bucket ===" -ForegroundColor Cyan

# Check if bucket exists
$bucketExists = aws s3api head-bucket --bucket $ARTIFACTS_BUCKET 2>&1
if ($LASTEXITCODE -eq 0) {
    Write-Host "Bucket '$ARTIFACTS_BUCKET' already exists" -ForegroundColor Yellow
} else {
    # Create bucket (note: us-east-1 doesn't need LocationConstraint)
    if ($AWS_REGION -eq "us-east-1") {
        aws s3api create-bucket --bucket $ARTIFACTS_BUCKET --region $AWS_REGION
    } else {
        aws s3api create-bucket --bucket $ARTIFACTS_BUCKET --region $AWS_REGION `
            --create-bucket-configuration LocationConstraint=$AWS_REGION
    }
    Write-Host "Created S3 bucket: $ARTIFACTS_BUCKET" -ForegroundColor Green
}

# Enable versioning
aws s3api put-bucket-versioning --bucket $ARTIFACTS_BUCKET `
    --versioning-configuration Status=Enabled
Write-Host "Enabled versioning on bucket" -ForegroundColor Green

# Block public access
aws s3api put-public-access-block --bucket $ARTIFACTS_BUCKET `
    --public-access-block-configuration "BlockPublicAcls=true,IgnorePublicAcls=true,BlockPublicPolicy=true,RestrictPublicBuckets=true"
Write-Host "Blocked public access on bucket" -ForegroundColor Green

# -----------------------------------------------------------------------------
# STEP 2: Create IAM Role for Lambda
# -----------------------------------------------------------------------------
Write-Host "`n=== Step 2: Creating Lambda IAM Role ===" -ForegroundColor Cyan

# Update policy files with account ID
$lambdaTrustPolicy = Get-Content "iam-policies/lambda-trust-policy.json" -Raw
$lambdaExecPolicy = (Get-Content "iam-policies/lambda-execution-policy.json" -Raw) -replace "ACCOUNT_ID", $AWS_ACCOUNT_ID

# Check if role exists
$roleExists = aws iam get-role --role-name $LAMBDA_ROLE 2>&1
if ($LASTEXITCODE -eq 0) {
    Write-Host "Lambda role '$LAMBDA_ROLE' already exists" -ForegroundColor Yellow
} else {
    # Create Lambda execution role
    aws iam create-role --role-name $LAMBDA_ROLE `
        --assume-role-policy-document $lambdaTrustPolicy `
        --description "Execution role for $PROJECT_NAME Lambda function"
    Write-Host "Created Lambda IAM role: $LAMBDA_ROLE" -ForegroundColor Green
}

# Attach basic execution policy
aws iam attach-role-policy --role-name $LAMBDA_ROLE `
    --policy-arn "arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole"
Write-Host "Attached AWSLambdaBasicExecutionRole policy" -ForegroundColor Green

# Wait for role to propagate
Write-Host "Waiting for IAM role to propagate (10 seconds)..." -ForegroundColor Yellow
Start-Sleep -Seconds 10

# -----------------------------------------------------------------------------
# STEP 3: Create Lambda Function
# -----------------------------------------------------------------------------
Write-Host "`n=== Step 3: Creating Lambda Function ===" -ForegroundColor Cyan

# Check if function exists
$funcExists = aws lambda get-function --function-name $PROJECT_NAME --region $AWS_REGION 2>&1
if ($LASTEXITCODE -eq 0) {
    Write-Host "Lambda function '$PROJECT_NAME' already exists" -ForegroundColor Yellow
} else {
    # Create a placeholder zip file for initial deployment
    $placeholderCode = @"
exports.handler = async (event) => {
    return {
        statusCode: 200,
        body: JSON.stringify({ message: 'Placeholder - deploy via CI/CD' })
    };
};
"@
    $placeholderCode | Out-File -FilePath "index.js" -Encoding UTF8
    Compress-Archive -Path "index.js" -DestinationPath "placeholder.zip" -Force
    
    # Create Lambda function
    aws lambda create-function `
        --function-name $PROJECT_NAME `
        --runtime "nodejs20.x" `
        --role "arn:aws:iam::${AWS_ACCOUNT_ID}:role/$LAMBDA_ROLE" `
        --handler "index.handler" `
        --zip-file "fileb://placeholder.zip" `
        --timeout 30 `
        --memory-size 256 `
        --region $AWS_REGION `
        --description "TypeScript Lambda deployed via CodeBuild CI/CD"
    
    # Cleanup placeholder files
    Remove-Item "index.js", "placeholder.zip" -Force
    
    Write-Host "Created Lambda function: $PROJECT_NAME" -ForegroundColor Green
}

# -----------------------------------------------------------------------------
# STEP 4: Create IAM Role for CodeBuild
# -----------------------------------------------------------------------------
Write-Host "`n=== Step 4: Creating CodeBuild IAM Role ===" -ForegroundColor Cyan

# Update policy with account ID
$codebuildTrustPolicy = Get-Content "iam-policies/codebuild-trust-policy.json" -Raw
$codebuildPermPolicy = (Get-Content "iam-policies/codebuild-permissions-policy.json" -Raw) -replace "ACCOUNT_ID", $AWS_ACCOUNT_ID

# Check if role exists
$cbRoleExists = aws iam get-role --role-name $CODEBUILD_ROLE 2>&1
if ($LASTEXITCODE -eq 0) {
    Write-Host "CodeBuild role '$CODEBUILD_ROLE' already exists" -ForegroundColor Yellow
} else {
    # Create CodeBuild service role
    aws iam create-role --role-name $CODEBUILD_ROLE `
        --assume-role-policy-document $codebuildTrustPolicy `
        --description "Service role for CodeBuild to deploy Lambda"
    Write-Host "Created CodeBuild IAM role: $CODEBUILD_ROLE" -ForegroundColor Green
}

# Save updated permissions policy to temp file and attach
$codebuildPermPolicy | Out-File -FilePath "temp-codebuild-policy.json" -Encoding UTF8
aws iam put-role-policy --role-name $CODEBUILD_ROLE `
    --policy-name "$PROJECT_NAME-codebuild-policy" `
    --policy-document file://temp-codebuild-policy.json
Remove-Item "temp-codebuild-policy.json" -Force
Write-Host "Attached CodeBuild permissions policy" -ForegroundColor Green

# Wait for role to propagate
Write-Host "Waiting for IAM role to propagate (10 seconds)..." -ForegroundColor Yellow
Start-Sleep -Seconds 10

# -----------------------------------------------------------------------------
# STEP 5: Create SNS Topic for Notifications
# -----------------------------------------------------------------------------
Write-Host "`n=== Step 5: Creating SNS Topic ===" -ForegroundColor Cyan

# Create SNS topic
$SNS_TOPIC_ARN = aws sns create-topic --name $SNS_TOPIC --region $AWS_REGION --query TopicArn --output text
Write-Host "Created/retrieved SNS topic: $SNS_TOPIC_ARN" -ForegroundColor Green

# Subscribe email
aws sns subscribe --topic-arn $SNS_TOPIC_ARN --protocol email --notification-endpoint $NOTIFICATION_EMAIL --region $AWS_REGION
Write-Host "Email subscription created for: $NOTIFICATION_EMAIL" -ForegroundColor Green
Write-Host "IMPORTANT: Check your email and confirm the subscription!" -ForegroundColor Yellow

# -----------------------------------------------------------------------------
# STEP 6: Create CodeBuild Project
# -----------------------------------------------------------------------------
Write-Host "`n=== Step 6: Creating CodeBuild Project ===" -ForegroundColor Cyan

# Check if project exists
$projectExists = aws codebuild batch-get-projects --names $CODEBUILD_PROJECT --region $AWS_REGION --query "projects[0].name" --output text 2>&1
if ($projectExists -eq $CODEBUILD_PROJECT) {
    Write-Host "CodeBuild project '$CODEBUILD_PROJECT' already exists" -ForegroundColor Yellow
} else {
    # Create CodeBuild project JSON
    $codebuildProject = @"
{
    "name": "$CODEBUILD_PROJECT",
    "description": "CI/CD pipeline for $PROJECT_NAME Lambda function",
    "source": {
        "type": "GITHUB",
        "location": "https://github.com/$GITHUB_OWNER/$GITHUB_REPO.git",
        "gitCloneDepth": 1,
        "buildspec": "buildspec.yml",
        "auth": {
            "type": "OAUTH"
        },
        "reportBuildStatus": true
    },
    "sourceVersion": "refs/heads/$GITHUB_BRANCH",
    "artifacts": {
        "type": "S3",
        "location": "$ARTIFACTS_BUCKET",
        "path": "builds",
        "name": "$PROJECT_NAME",
        "packaging": "ZIP"
    },
    "cache": {
        "type": "S3",
        "location": "$ARTIFACTS_BUCKET/cache"
    },
    "environment": {
        "type": "LINUX_CONTAINER",
        "image": "aws/codebuild/amazonlinux2-x86_64-standard:5.0",
        "computeType": "BUILD_GENERAL1_SMALL",
        "environmentVariables": [
            {
                "name": "LAMBDA_FUNCTION_NAME",
                "value": "$PROJECT_NAME",
                "type": "PLAINTEXT"
            },
            {
                "name": "AWS_DEPLOY_REGION",
                "value": "$AWS_REGION",
                "type": "PLAINTEXT"
            },
            {
                "name": "ARTIFACTS_BUCKET",
                "value": "$ARTIFACTS_BUCKET",
                "type": "PLAINTEXT"
            }
        ]
    },
    "serviceRole": "arn:aws:iam::${AWS_ACCOUNT_ID}:role/$CODEBUILD_ROLE",
    "timeoutInMinutes": 15,
    "queuedTimeoutInMinutes": 30,
    "logsConfig": {
        "cloudWatchLogs": {
            "status": "ENABLED",
            "groupName": "/aws/codebuild/$CODEBUILD_PROJECT"
        }
    },
    "badgeEnabled": true
}
"@
    $codebuildProject | Out-File -FilePath "codebuild-project.json" -Encoding UTF8
    
    aws codebuild create-project --cli-input-json file://codebuild-project.json --region $AWS_REGION
    Remove-Item "codebuild-project.json" -Force
    
    Write-Host "Created CodeBuild project: $CODEBUILD_PROJECT" -ForegroundColor Green
}

# -----------------------------------------------------------------------------
# STEP 7: Create GitHub Webhook
# -----------------------------------------------------------------------------
Write-Host "`n=== Step 7: Setting Up GitHub Webhook ===" -ForegroundColor Cyan

# Create webhook for push events on main branch
aws codebuild create-webhook `
    --project-name $CODEBUILD_PROJECT `
    --filter-groups "[[{`"type`":`"EVENT`",`"pattern`":`"PUSH`"},{`"type`":`"HEAD_REF`",`"pattern`":`"^refs/heads/$GITHUB_BRANCH$`"}]]" `
    --region $AWS_REGION 2>&1

if ($LASTEXITCODE -eq 0) {
    Write-Host "GitHub webhook created successfully" -ForegroundColor Green
} else {
    Write-Host "Webhook may already exist or requires GitHub OAuth connection first" -ForegroundColor Yellow
    Write-Host "See SETUP-GUIDE.md for manual webhook setup instructions" -ForegroundColor Yellow
}

# -----------------------------------------------------------------------------
# STEP 8: Create CloudWatch Event Rule for Build Notifications
# -----------------------------------------------------------------------------
Write-Host "`n=== Step 8: Setting Up Build Notifications ===" -ForegroundColor Cyan

# Create EventBridge rule for build state changes
$eventPattern = @"
{
    "source": ["aws.codebuild"],
    "detail-type": ["CodeBuild Build State Change"],
    "detail": {
        "project-name": ["$CODEBUILD_PROJECT"],
        "build-status": ["SUCCEEDED", "FAILED", "STOPPED"]
    }
}
"@
$eventPattern | Out-File -FilePath "event-pattern.json" -Encoding UTF8

aws events put-rule `
    --name "$CODEBUILD_PROJECT-notifications" `
    --event-pattern file://event-pattern.json `
    --state ENABLED `
    --description "Notify on CodeBuild build completion" `
    --region $AWS_REGION

# Add SNS as target
aws events put-targets `
    --rule "$CODEBUILD_PROJECT-notifications" `
    --targets "Id=1,Arn=$SNS_TOPIC_ARN" `
    --region $AWS_REGION

Remove-Item "event-pattern.json" -Force
Write-Host "Build notifications configured" -ForegroundColor Green

# -----------------------------------------------------------------------------
# SUMMARY
# -----------------------------------------------------------------------------
Write-Host "`n" -NoNewline
Write-Host "=============================================================================" -ForegroundColor Green
Write-Host " SETUP COMPLETE!" -ForegroundColor Green
Write-Host "=============================================================================" -ForegroundColor Green
Write-Host ""
Write-Host "Resources Created:" -ForegroundColor Cyan
Write-Host "  - S3 Bucket:        $ARTIFACTS_BUCKET"
Write-Host "  - Lambda Function:  $PROJECT_NAME"
Write-Host "  - Lambda Role:      $LAMBDA_ROLE"
Write-Host "  - CodeBuild Project: $CODEBUILD_PROJECT"
Write-Host "  - CodeBuild Role:   $CODEBUILD_ROLE"
Write-Host "  - SNS Topic:        $SNS_TOPIC"
Write-Host ""
Write-Host "Next Steps:" -ForegroundColor Yellow
Write-Host "  1. Confirm the SNS email subscription (check your inbox)"
Write-Host "  2. Connect GitHub to CodeBuild (if not already done):"
Write-Host "     - Go to AWS Console > CodeBuild > $CODEBUILD_PROJECT > Edit > Source"
Write-Host "     - Click 'Connect to GitHub' and authorize"
Write-Host "  3. Push code to the '$GITHUB_BRANCH' branch to trigger a build"
Write-Host ""
Write-Host "Useful Commands:" -ForegroundColor Cyan
Write-Host "  Start build manually:  aws codebuild start-build --project-name $CODEBUILD_PROJECT"
Write-Host "  View build logs:       aws logs tail /aws/codebuild/$CODEBUILD_PROJECT --follow"
Write-Host "  Invoke Lambda:         aws lambda invoke --function-name $PROJECT_NAME out.json"
Write-Host ""
