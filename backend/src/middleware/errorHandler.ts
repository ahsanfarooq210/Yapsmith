import { Request, Response, NextFunction } from 'express';

export const errorHandler = (
  err: Error,
  _req: Request,
  res: Response,
  _next: NextFunction // Express needs all 4 params to treat this as an error handler
) => {
  console.error(err.stack);
  
  res.status(500).json({
    status: 'error',
    message: err.message || 'Internal Server Error',
  });
};
