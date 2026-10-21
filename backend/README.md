# Backend - Node.js + Express + TypeScript

A RESTful API server built with Node.js, Express, and TypeScript.

## Tech Stack

- **Node.js** - JavaScript runtime
- **Express** - Web framework
- **TypeScript** - Type-safe JavaScript
- **ts-node-dev** - Development server with hot reload

## Project Structure

```
backend/
├── src/
│   ├── server.ts              # Main server file
│   ├── controllers/           # Request handlers
│   │   └── api.controller.ts  # API controllers
│   ├── routes/                # Route definitions
│   │   └── api.routes.ts      # API routes
│   ├── middleware/            # Custom middleware
│   │   └── errorHandler.ts    # Error handling
│   ├── models/                # Data models
│   └── config/                # Configuration files
├── dist/                      # Compiled JavaScript (generated)
├── package.json              # Dependencies and scripts
├── tsconfig.json             # TypeScript configuration
└── .env                      # Environment variables
```

## Getting Started

### Install Dependencies

```bash
cd backend
npm install
```

### Environment Variables

Create or edit `.env` file:

```env
PORT=5000
NODE_ENV=development
```

### Run Development Server

```bash
npm run dev
```

The server will start at `http://localhost:5000`

### Build for Production

```bash
npm run build
```

### Start Production Server

```bash
npm start
```

## Available Scripts

- `npm run dev` - Start development server with hot reload
- `npm run build` - Compile TypeScript to JavaScript
- `npm start` - Run production server
- `npm run lint` - Run ESLint

## API Endpoints

### Health Check
```
GET /api/health
```
Returns server status and timestamp.

### Get Data
```
GET /api/data
```
Returns sample data array.

## Adding New Routes

1. Create controller in `src/controllers/`
2. Create route file in `src/routes/`
3. Import and use route in `src/server.ts`

## Error Handling

The application uses a centralized error handler middleware located in `src/middleware/errorHandler.ts`.
