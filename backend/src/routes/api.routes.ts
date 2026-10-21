import { Router } from 'express';
import { getHealth, getData } from '../controllers/api.controller';
import { getUsage, rewrite } from '../controllers/rewrite.controller';

const router = Router();

// Health check route
router.get('/health', getHealth);

// Example data route
router.get('/data', getData);

// Reword free tier
router.get('/usage', getUsage);
router.post('/rewrite', rewrite);

export default router;
