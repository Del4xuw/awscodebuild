/**
 * AWS Lambda Handler - Main Entry Point
 * 
 * This is the main handler for the Lambda function.
 * Configured in Lambda as: index.handler
 */

import type { 
  APIGatewayProxyEvent, 
  APIGatewayProxyResult, 
  Context 
} from 'aws-lambda';

// Types
interface RequestBody {
  name?: string;
  action?: string;
}

interface ResponseBody {
  message: string;
  timestamp: string;
  requestId: string;
  input?: RequestBody;
}

/**
 * Main Lambda handler function
 * 
 * @param event - API Gateway proxy event
 * @param context - Lambda context
 * @returns API Gateway proxy result
 */
export const handler = async (
  event: APIGatewayProxyEvent,
  context: Context
): Promise<APIGatewayProxyResult> => {
  // Log incoming request (for CloudWatch)
  console.info('Received event:', JSON.stringify(event, null, 2));
  console.info('Request ID:', context.awsRequestId);

  try {
    // Parse request body if present
    let body: RequestBody = {};
    if (event.body !== null && event.body !== undefined) {
      try {
        body = JSON.parse(event.body) as RequestBody;
      } catch {
        return createResponse(400, {
          message: 'Invalid JSON in request body',
          timestamp: new Date().toISOString(),
          requestId: context.awsRequestId,
        });
      }
    }

    // Process the request
    const result = processRequest(body, context.awsRequestId);

    return createResponse(200, result);

  } catch (error) {
    console.error('Error processing request:', error);
    
    return createResponse(500, {
      message: 'Internal server error',
      timestamp: new Date().toISOString(),
      requestId: context.awsRequestId,
    });
  }
};

/**
 * Process the incoming request
 * 
 * @param body - Parsed request body
 * @param requestId - AWS request ID
 * @returns Response body
 */
function processRequest(body: RequestBody, requestId: string): ResponseBody {
  const name = body.name ?? 'World';
  const action = body.action ?? 'greet';

  let message: string;
  switch (action) {
    case 'greet':
      message = `Hello, ${name}!`;
      break;
    case 'farewell':
      message = `Goodbye, ${name}!`;
      break;
    default:
      message = `Unknown action: ${action}`;
  }

  return {
    message,
    timestamp: new Date().toISOString(),
    requestId,
    input: body,
  };
}

/**
 * Create a standardized API Gateway response
 * 
 * @param statusCode - HTTP status code
 * @param body - Response body
 * @returns API Gateway proxy result
 */
function createResponse(
  statusCode: number, 
  body: ResponseBody
): APIGatewayProxyResult {
  return {
    statusCode,
    headers: {
      'Content-Type': 'application/json',
      'Access-Control-Allow-Origin': '*',
      'Access-Control-Allow-Headers': 'Content-Type',
      'Access-Control-Allow-Methods': 'GET, POST, OPTIONS',
    },
    body: JSON.stringify(body),
  };
}

// Export for testing
export { processRequest, createResponse };
export type { RequestBody, ResponseBody };
