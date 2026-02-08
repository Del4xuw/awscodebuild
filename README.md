# TypeScript Lambda with AWS CodeBuild CI/CD

A production-ready Node.js 20 TypeScript Lambda function with automated CI/CD pipeline using AWS CodeBuild.

## Features

- ✅ TypeScript with strict type checking
- ✅ ESLint + Prettier for code quality
- ✅ Jest for testing with coverage reports
- ✅ Automated deployment via AWS CodeBuild
- ✅ GitHub webhook triggers on push to main
- ✅ SNS notifications for build status
- ✅ S3 artifact storage with caching

## Quick Start

### 1. Install Dependencies

```powershell
npm install
```

### 2. Development

```powershell
# Build TypeScript
npm run build

# Run tests
npm test

# Lint code
npm run lint

# Watch mode
npm run build:watch
```

### 3. Deploy Infrastructure

Edit configuration in `setup-aws-infrastructure.ps1`:

```powershell
$PROJECT_NAME = "my-typescript-lambda"
$GITHUB_OWNER = "your-github-username"
$GITHUB_REPO = "your-repo-name"
$NOTIFICATION_EMAIL = "your-email@example.com"
```

Run the setup:

```powershell
.\setup-aws-infrastructure.ps1
```

### 4. Push to Deploy

```powershell
git add .
git commit -m "Initial commit"
git push origin main
```

CodeBuild will automatically build, test, and deploy to Lambda.

## Project Structure

```
lambda-cicd/
├── src/
│   ├── index.ts          # Lambda handler
│   └── index.test.ts     # Unit tests
├── iam-policies/
│   ├── codebuild-trust-policy.json
│   ├── codebuild-permissions-policy.json
│   ├── lambda-trust-policy.json
│   └── lambda-execution-policy.json
├── buildspec.yml         # CodeBuild configuration
├── setup-aws-infrastructure.ps1
├── deploy.ps1            # Manual deployment script
├── package.json
├── tsconfig.json
├── jest.config.js
├── .eslintrc.json
├── .prettierrc
├── .gitignore
├── env.example
├── SETUP-GUIDE.md        # Detailed setup documentation
└── README.md
```

## Available Scripts

| Script | Description |
|--------|-------------|
| `npm run build` | Compile TypeScript |
| `npm run lint` | Run ESLint |
| `npm run lint:fix` | Fix ESLint issues |
| `npm test` | Run tests with coverage |
| `npm run format` | Format code with Prettier |

## Manual Deployment

For emergency deployments without CI/CD:

```powershell
.\deploy.ps1 -FunctionName "my-typescript-lambda" -Region "us-east-1"
```

## Configuration

### Environment Variables

See `env.example` for all configuration options.

**Non-sensitive** (set in CodeBuild):
- `LAMBDA_FUNCTION_NAME`
- `AWS_DEPLOY_REGION`
- `ARTIFACTS_BUCKET`

**Sensitive** (use Parameter Store):
```powershell
aws ssm put-parameter --name "/myapp/production/api-key" --value "secret" --type SecureString
```

## Monitoring

### View Build Logs

```powershell
aws logs tail /aws/codebuild/my-typescript-lambda-build --follow
```

### View Lambda Logs

```powershell
aws logs tail /aws/lambda/my-typescript-lambda --follow
```

### Invoke Lambda

```powershell
aws lambda invoke --function-name my-typescript-lambda --payload '{"name":"World"}' response.json
```

## Documentation

See [SETUP-GUIDE.md](SETUP-GUIDE.md) for:
- Complete AWS Console setup instructions
- IAM policy explanations
- GitHub webhook configuration
- Troubleshooting guide
- Common errors and solutions

## Cost Estimate

~$6/month for typical usage (100 builds, 1M Lambda invocations)

## License

MIT
