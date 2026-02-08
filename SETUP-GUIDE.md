# AWS CodeBuild CI/CD Setup Guide for Node.js TypeScript Lambda

Complete guide to set up automated CI/CD pipeline for deploying TypeScript Lambda functions.

---

## Table of Contents

1. [Prerequisites](#prerequisites)
2. [Quick Start (Automated)](#quick-start-automated)
3. [Manual AWS Console Setup](#manual-aws-console-setup)
4. [GitHub Webhook Configuration](#github-webhook-configuration)
5. [Lambda Function Preparation](#lambda-function-preparation)
6. [SNS Notifications Setup](#sns-notifications-setup)
7. [Environment Variables & Secrets](#environment-variables--secrets)
8. [Testing the Pipeline](#testing-the-pipeline)
9. [Troubleshooting](#troubleshooting)
10. [Common Errors & Solutions](#common-errors--solutions)

---

## Prerequisites

### Required Tools
- AWS CLI v2 installed and configured
- Node.js 20.x
- Git
- GitHub account with repository access

### AWS Permissions Required
Your AWS user/role needs these permissions to run the setup:
- `iam:CreateRole`, `iam:PutRolePolicy`, `iam:AttachRolePolicy`
- `s3:CreateBucket`, `s3:PutBucketVersioning`
- `lambda:CreateFunction`, `lambda:UpdateFunctionCode`
- `codebuild:CreateProject`, `codebuild:CreateWebhook`
- `sns:CreateTopic`, `sns:Subscribe`
- `events:PutRule`, `events:PutTargets`

### Verify AWS CLI Configuration
```powershell
aws sts get-caller-identity
```

---

## Quick Start (Automated)

1. **Edit configuration** in `setup-aws-infrastructure.ps1`:
   ```powershell
   $AWS_REGION = "us-east-1"
   $PROJECT_NAME = "my-typescript-lambda"
   $GITHUB_OWNER = "your-github-username"
   $GITHUB_REPO = "your-repo-name"
   $NOTIFICATION_EMAIL = "your-email@example.com"
   ```

2. **Run the setup script**:
   ```powershell
   cd C:\Users\Kevin\lambda-cicd
   .\setup-aws-infrastructure.ps1
   ```

3. **Confirm SNS email subscription** (check your inbox)

4. **Connect GitHub in AWS Console**:
   - Go to CodeBuild > Your Project > Edit > Source
   - Click "Connect to GitHub" and authorize

5. **Push code to trigger build**

---

## Manual AWS Console Setup

### Step 1: Create S3 Bucket

1. Go to **S3 Console** > Create bucket
2. **Bucket name**: `my-lambda-artifacts-bucket` (must be globally unique)
3. **Region**: us-east-1 (or your preferred region)
4. **Block Public Access**: Enable all
5. **Bucket Versioning**: Enable
6. Click **Create bucket**

### Step 2: Create Lambda Execution Role

1. Go to **IAM Console** > Roles > Create role
2. **Trusted entity**: AWS service > Lambda
3. **Permissions**: 
   - Attach `AWSLambdaBasicExecutionRole`
4. **Role name**: `my-typescript-lambda-lambda-role`
5. Click **Create role**

### Step 3: Create Lambda Function

1. Go to **Lambda Console** > Create function
2. **Function name**: `my-typescript-lambda`
3. **Runtime**: Node.js 20.x
4. **Architecture**: x86_64
5. **Execution role**: Use existing > `my-typescript-lambda-lambda-role`
6. **Advanced settings**:
   - **Memory**: 256 MB (adjust based on needs)
   - **Timeout**: 30 seconds
   - **Enable X-Ray tracing**: Yes (optional)
7. Click **Create function**

### Step 4: Create CodeBuild Service Role

1. Go to **IAM Console** > Roles > Create role
2. **Trusted entity**: AWS service > CodeBuild
3. **Permissions**: Skip (we'll add custom policy)
4. **Role name**: `my-typescript-lambda-codebuild-role`
5. Click **Create role**

6. **Add inline policy**:
   - Go to the role > Add permissions > Create inline policy
   - Switch to JSON tab
   - Paste contents from `iam-policies/codebuild-permissions-policy.json`
   - Replace `ACCOUNT_ID` with your AWS account ID
   - **Policy name**: `my-typescript-lambda-codebuild-policy`

### Step 5: Create CodeBuild Project

1. Go to **CodeBuild Console** > Create build project

2. **Project configuration**:
   - **Project name**: `my-typescript-lambda-build`
   - **Description**: CI/CD pipeline for TypeScript Lambda

3. **Source**:
   - **Source provider**: GitHub
   - **Repository**: Connect using OAuth (authorize AWS)
   - **Repository URL**: `https://github.com/owner/repo`
   - **Source version**: `refs/heads/main`

4. **Primary source webhook events**:
   - Check "Rebuild every time a code change is pushed"
   - **Event type**: PUSH
   - **Filter group**: HEAD_REF = `^refs/heads/main$`

5. **Environment**:
   - **Environment image**: Managed image
   - **Operating system**: Amazon Linux 2
   - **Runtime**: Standard
   - **Image**: aws/codebuild/amazonlinux2-x86_64-standard:5.0
   - **Service role**: Existing > `my-typescript-lambda-codebuild-role`

6. **Environment variables**:
   | Name | Value | Type |
   |------|-------|------|
   | LAMBDA_FUNCTION_NAME | my-typescript-lambda | Plaintext |
   | AWS_DEPLOY_REGION | us-east-1 | Plaintext |
   | ARTIFACTS_BUCKET | my-lambda-artifacts-bucket | Plaintext |

7. **Buildspec**:
   - **Build specifications**: Use a buildspec file
   - **Buildspec name**: buildspec.yml

8. **Artifacts**:
   - **Type**: Amazon S3
   - **Bucket name**: my-lambda-artifacts-bucket
   - **Path prefix**: builds
   - **Artifacts packaging**: Zip

9. **Cache**:
   - **Type**: Amazon S3
   - **Bucket**: my-lambda-artifacts-bucket
   - **Path prefix**: cache

10. **Logs**:
    - **CloudWatch logs**: Enable
    - **Group name**: /aws/codebuild/my-typescript-lambda-build

11. Click **Create build project**

---

## GitHub Webhook Configuration

### Option A: Automatic (via CodeBuild)

When you enable webhooks in CodeBuild project settings:
1. CodeBuild automatically creates a webhook in your GitHub repo
2. No manual configuration needed
3. Check GitHub repo > Settings > Webhooks to verify

### Option B: Manual GitHub Webhook

1. Go to **GitHub** > Your repo > Settings > Webhooks > Add webhook

2. **Payload URL**: 
   ```
   https://codebuild.us-east-1.amazonaws.com/webhooks?t=<token>
   ```
   (Get this from CodeBuild project > Build details > Primary source webhook events)

3. **Content type**: `application/json`

4. **Secret**: (Optional, from CodeBuild webhook settings)

5. **Events**: Select "Just the push event"

6. Click **Add webhook**

### Webhook Filter Configuration

To only trigger on pushes to main branch:
```json
[
  {
    "type": "EVENT",
    "pattern": "PUSH"
  },
  {
    "type": "HEAD_REF", 
    "pattern": "^refs/heads/main$"
  }
]
```

### AWS CLI Webhook Command
```powershell
aws codebuild create-webhook `
    --project-name my-typescript-lambda-build `
    --filter-groups "[[{`"type`":`"EVENT`",`"pattern`":`"PUSH`"},{`"type`":`"HEAD_REF`",`"pattern`":`"^refs/heads/main$`"}]]"
```

---

## Lambda Function Preparation

### Lambda Configuration Checklist

| Setting | Recommended Value | Notes |
|---------|-------------------|-------|
| Runtime | Node.js 20.x | Latest LTS |
| Handler | index.handler | Matches dist/index.js exports.handler |
| Memory | 256-512 MB | Adjust based on workload |
| Timeout | 30 seconds | Max 15 minutes |
| Architecture | x86_64 | Or arm64 for Graviton |

### Handler Configuration

Your Lambda handler must match the compiled output:

```typescript
// src/index.ts
export const handler = async (event: any, context: any) => {
  // Your code here
  return {
    statusCode: 200,
    body: JSON.stringify({ message: 'Success' })
  };
};
```

Compiled to `dist/index.js` → Handler: `index.handler`

### Environment Variables for Lambda

Configure in Lambda Console > Configuration > Environment variables:

```
NODE_ENV=production
LOG_LEVEL=info
```

For secrets, use:
- **Parameter Store**: For config values
- **Secrets Manager**: For credentials

### Memory & Timeout Recommendations

| Use Case | Memory | Timeout |
|----------|--------|---------|
| Simple API | 128-256 MB | 10s |
| Data processing | 512-1024 MB | 60s |
| Heavy computation | 1024-3008 MB | 300s |

---

## SNS Notifications Setup

### Create SNS Topic

```powershell
# Create topic
aws sns create-topic --name codebuild-notifications --region us-east-1

# Subscribe email
aws sns subscribe `
    --topic-arn arn:aws:sns:us-east-1:ACCOUNT_ID:codebuild-notifications `
    --protocol email `
    --notification-endpoint your-email@example.com
```

**Important**: Check your email and click the confirmation link!

### Create EventBridge Rule

```powershell
# Create rule for build state changes
aws events put-rule `
    --name my-typescript-lambda-build-notifications `
    --event-pattern '{\"source\":[\"aws.codebuild\"],\"detail-type\":[\"CodeBuild Build State Change\"],\"detail\":{\"project-name\":[\"my-typescript-lambda-build\"],\"build-status\":[\"SUCCEEDED\",\"FAILED\",\"STOPPED\"]}}' `
    --state ENABLED

# Add SNS as target
aws events put-targets `
    --rule my-typescript-lambda-build-notifications `
    --targets "Id=1,Arn=arn:aws:sns:us-east-1:ACCOUNT_ID:codebuild-notifications"
```

### AWS Console Setup

1. Go to **Amazon EventBridge** > Rules > Create rule
2. **Name**: `my-typescript-lambda-build-notifications`
3. **Event pattern**:
   ```json
   {
     "source": ["aws.codebuild"],
     "detail-type": ["CodeBuild Build State Change"],
     "detail": {
       "project-name": ["my-typescript-lambda-build"],
       "build-status": ["SUCCEEDED", "FAILED", "STOPPED"]
     }
   }
   ```
4. **Target**: SNS topic > `codebuild-notifications`

---

## Environment Variables & Secrets

### Non-Sensitive Variables (CodeBuild Project)

Set directly in CodeBuild project environment variables:
- `LAMBDA_FUNCTION_NAME`
- `AWS_DEPLOY_REGION`
- `ARTIFACTS_BUCKET`
- `NODE_ENV`

### Sensitive Variables (Parameter Store)

```powershell
# Store secret
aws ssm put-parameter `
    --name "/myapp/production/api-key" `
    --value "your-secret-api-key" `
    --type "SecureString" `
    --region us-east-1

# Reference in buildspec.yml
# parameter-store:
#   EXTERNAL_API_KEY: "/myapp/production/api-key"
```

### Highly Sensitive (Secrets Manager)

```powershell
# Store secret
aws secretsmanager create-secret `
    --name "myapp/database-password" `
    --secret-string "super-secret-password" `
    --region us-east-1

# Reference in buildspec.yml
# secrets-manager:
#   DB_PASSWORD: "myapp/database-password"
```

---

## Testing the Pipeline

### Trigger Build Manually

```powershell
# Start build
aws codebuild start-build --project-name my-typescript-lambda-build

# Watch logs
aws logs tail /aws/codebuild/my-typescript-lambda-build --follow
```

### Test Lambda Function

```powershell
# Invoke Lambda
aws lambda invoke `
    --function-name my-typescript-lambda `
    --payload '{"test": "data"}' `
    --cli-binary-format raw-in-base64-out `
    response.json

# View response
Get-Content response.json
```

### Verify Deployment

```powershell
aws lambda get-function-configuration `
    --function-name my-typescript-lambda `
    --query '{LastModified: LastModified, CodeSize: CodeSize, Runtime: Runtime}'
```

---

## Troubleshooting

### View Build Logs

```powershell
# Get recent builds
aws codebuild list-builds-for-project `
    --project-name my-typescript-lambda-build `
    --max-results 5

# Get build details
aws codebuild batch-get-builds --ids <build-id>

# Stream logs
aws logs tail /aws/codebuild/my-typescript-lambda-build --follow
```

### Common Issues

1. **Build fails at npm ci**
   - Ensure `package-lock.json` exists and is committed
   - Check Node.js version matches

2. **Lambda deployment fails**
   - Verify CodeBuild role has `lambda:UpdateFunctionCode`
   - Check Lambda function name matches

3. **Webhook not triggering**
   - Verify webhook exists in GitHub repo settings
   - Check filter patterns match branch name

---

## Common Errors & Solutions

### Error: "AccessDenied when calling UpdateFunctionCode"

**Cause**: CodeBuild role missing Lambda permissions

**Solution**:
```json
{
  "Effect": "Allow",
  "Action": ["lambda:UpdateFunctionCode", "lambda:GetFunction"],
  "Resource": "arn:aws:lambda:us-east-1:ACCOUNT_ID:function:my-typescript-lambda"
}
```

### Error: "npm ci: package-lock.json not found"

**Cause**: package-lock.json not committed to repo

**Solution**:
```powershell
npm install
git add package-lock.json
git commit -m "Add package-lock.json"
git push
```

### Error: "zip: command not found"

**Cause**: Using wrong build image

**Solution**: Use `aws/codebuild/amazonlinux2-x86_64-standard:5.0` image

### Error: "ResourceNotFoundException: Function not found"

**Cause**: Lambda function doesn't exist or wrong name

**Solution**:
1. Verify function exists: `aws lambda get-function --function-name my-typescript-lambda`
2. Check `LAMBDA_FUNCTION_NAME` environment variable

### Error: "Package size exceeds Lambda limit"

**Cause**: Deployment zip > 50MB

**Solution**:
- Use `npm ci --production` (excludes devDependencies)
- Add unnecessary files to `.npmignore`
- Consider Lambda Layers for large dependencies

### Error: "GitHub OAuth connection required"

**Cause**: CodeBuild not authorized to access GitHub

**Solution**:
1. Go to CodeBuild > Project > Edit > Source
2. Click "Connect to GitHub"
3. Authorize AWS CodeBuild

---

## Useful AWS CLI Commands Reference

```powershell
# === CodeBuild ===
# Start build
aws codebuild start-build --project-name my-typescript-lambda-build

# Stop build
aws codebuild stop-build --id <build-id>

# List builds
aws codebuild list-builds-for-project --project-name my-typescript-lambda-build

# === Lambda ===
# Update function code (manual)
aws lambda update-function-code --function-name my-typescript-lambda --zip-file fileb://lambda.zip

# Update function config
aws lambda update-function-configuration --function-name my-typescript-lambda --timeout 60

# View logs
aws logs tail /aws/lambda/my-typescript-lambda --follow

# === S3 ===
# List artifacts
aws s3 ls s3://my-lambda-artifacts-bucket/deployments/ --recursive

# Download artifact
aws s3 cp s3://my-lambda-artifacts-bucket/deployments/latest.zip ./

# === IAM ===
# List role policies
aws iam list-role-policies --role-name my-typescript-lambda-codebuild-role
aws iam list-attached-role-policies --role-name my-typescript-lambda-codebuild-role
```

---

## Cost Estimation

| Service | Estimated Monthly Cost |
|---------|----------------------|
| CodeBuild (general1.small, 100 builds/month × 5 min) | ~$2.50 |
| Lambda (256MB, 1M invocations, 200ms avg) | ~$0.50 |
| S3 (10GB artifacts) | ~$0.25 |
| CloudWatch Logs (5GB) | ~$2.50 |
| SNS (1000 notifications) | ~$0.01 |
| **Total** | **~$6/month** |

---

## Security Best Practices

1. **Never hardcode secrets** - Use Parameter Store or Secrets Manager
2. **Minimum privilege IAM** - Only grant required permissions
3. **Enable CloudTrail** - Audit all API calls
4. **Use VPC** - For Lambda accessing private resources
5. **Enable encryption** - S3 bucket encryption, Lambda env var encryption
6. **Rotate credentials** - Use automatic rotation for secrets
7. **Review dependencies** - Run `npm audit` regularly
