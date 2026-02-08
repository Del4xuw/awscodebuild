/**
 * Unit Tests for Lambda Handler
 */

import type { APIGatewayProxyEvent, Context } from 'aws-lambda';
import { handler, processRequest, createResponse } from './index';
import type { RequestBody, ResponseBody } from './index';

// Mock context
const mockContext: Context = {
  awsRequestId: 'test-request-id-12345',
  callbackWaitsForEmptyEventLoop: true,
  functionName: 'my-typescript-lambda',
  functionVersion: '$LATEST',
  invokedFunctionArn: 'arn:aws:lambda:us-east-1:123456789:function:my-typescript-lambda',
  memoryLimitInMB: '256',
  logGroupName: '/aws/lambda/my-typescript-lambda',
  logStreamName: '2024/01/01/[$LATEST]abc123',
  getRemainingTimeInMillis: () => 30000,
  done: () => {},
  fail: () => {},
  succeed: () => {},
};

// Helper to create mock API Gateway event
function createMockEvent(body?: object | null): APIGatewayProxyEvent {
  return {
    body: body !== undefined ? JSON.stringify(body) : null,
    headers: {},
    multiValueHeaders: {},
    httpMethod: 'POST',
    isBase64Encoded: false,
    path: '/test',
    pathParameters: null,
    queryStringParameters: null,
    multiValueQueryStringParameters: null,
    stageVariables: null,
    requestContext: {
      accountId: '123456789',
      apiId: 'test-api',
      authorizer: null,
      protocol: 'HTTP/1.1',
      httpMethod: 'POST',
      identity: {
        accessKey: null,
        accountId: null,
        apiKey: null,
        apiKeyId: null,
        caller: null,
        clientCert: null,
        cognitoAuthenticationProvider: null,
        cognitoAuthenticationType: null,
        cognitoIdentityId: null,
        cognitoIdentityPoolId: null,
        principalOrgId: null,
        sourceIp: '127.0.0.1',
        user: null,
        userAgent: 'test-agent',
        userArn: null,
      },
      path: '/test',
      stage: 'test',
      requestId: 'test-request',
      requestTimeEpoch: Date.now(),
      resourceId: 'test-resource',
      resourcePath: '/test',
    },
    resource: '/test',
  };
}

describe('Lambda Handler', () => {
  describe('handler', () => {
    it('should return 200 with greeting for valid request', async () => {
      const event = createMockEvent({ name: 'John', action: 'greet' });
      
      const result = await handler(event, mockContext);
      
      expect(result.statusCode).toBe(200);
      const body = JSON.parse(result.body) as ResponseBody;
      expect(body.message).toBe('Hello, John!');
      expect(body.requestId).toBe('test-request-id-12345');
    });

    it('should return 200 with default greeting when no body', async () => {
      const event = createMockEvent(null);
      
      const result = await handler(event, mockContext);
      
      expect(result.statusCode).toBe(200);
      const body = JSON.parse(result.body) as ResponseBody;
      expect(body.message).toBe('Hello, World!');
    });

    it('should return 200 with farewell message', async () => {
      const event = createMockEvent({ name: 'Jane', action: 'farewell' });
      
      const result = await handler(event, mockContext);
      
      expect(result.statusCode).toBe(200);
      const body = JSON.parse(result.body) as ResponseBody;
      expect(body.message).toBe('Goodbye, Jane!');
    });

    it('should return 400 for invalid JSON body', async () => {
      const event = createMockEvent(null);
      event.body = 'invalid json{';
      
      const result = await handler(event, mockContext);
      
      expect(result.statusCode).toBe(400);
      const body = JSON.parse(result.body) as ResponseBody;
      expect(body.message).toBe('Invalid JSON in request body');
    });

    it('should include CORS headers in response', async () => {
      const event = createMockEvent({ name: 'Test' });
      
      const result = await handler(event, mockContext);
      
      expect(result.headers).toBeDefined();
      expect(result.headers?.['Access-Control-Allow-Origin']).toBe('*');
      expect(result.headers?.['Content-Type']).toBe('application/json');
    });
  });

  describe('processRequest', () => {
    it('should greet with provided name', () => {
      const body: RequestBody = { name: 'Alice', action: 'greet' };
      
      const result = processRequest(body, 'req-123');
      
      expect(result.message).toBe('Hello, Alice!');
      expect(result.requestId).toBe('req-123');
      expect(result.input).toEqual(body);
    });

    it('should use default name when not provided', () => {
      const body: RequestBody = { action: 'greet' };
      
      const result = processRequest(body, 'req-456');
      
      expect(result.message).toBe('Hello, World!');
    });

    it('should handle unknown action', () => {
      const body: RequestBody = { name: 'Bob', action: 'unknown' };
      
      const result = processRequest(body, 'req-789');
      
      expect(result.message).toBe('Unknown action: unknown');
    });

    it('should include timestamp in response', () => {
      const body: RequestBody = {};
      const before = new Date().toISOString();
      
      const result = processRequest(body, 'req-000');
      
      const after = new Date().toISOString();
      expect(result.timestamp >= before).toBe(true);
      expect(result.timestamp <= after).toBe(true);
    });
  });

  describe('createResponse', () => {
    it('should create response with correct status code', () => {
      const body: ResponseBody = {
        message: 'Test',
        timestamp: '2024-01-01T00:00:00Z',
        requestId: 'test-id',
      };
      
      const result = createResponse(201, body);
      
      expect(result.statusCode).toBe(201);
    });

    it('should stringify body as JSON', () => {
      const body: ResponseBody = {
        message: 'Test message',
        timestamp: '2024-01-01T00:00:00Z',
        requestId: 'test-id',
      };
      
      const result = createResponse(200, body);
      
      const parsedBody = JSON.parse(result.body) as ResponseBody;
      expect(parsedBody.message).toBe('Test message');
    });

    it('should include all required headers', () => {
      const body: ResponseBody = {
        message: 'Test',
        timestamp: '2024-01-01T00:00:00Z',
        requestId: 'test-id',
      };
      
      const result = createResponse(200, body);
      
      expect(result.headers).toHaveProperty('Content-Type');
      expect(result.headers).toHaveProperty('Access-Control-Allow-Origin');
      expect(result.headers).toHaveProperty('Access-Control-Allow-Headers');
      expect(result.headers).toHaveProperty('Access-Control-Allow-Methods');
    });
  });
});
