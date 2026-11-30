import {defineSecret} from "firebase-functions/params";

export const OPENAI_KEY = defineSecret("OPENAI_KEY");

export const REGION = "asia-northeast3";

export const RATE_LIMIT_PER_HOUR = 80;
export const RATE_LIMIT_PER_DAY = 600;

export const ALLOWED_OPENAI_PATHS: ReadonlyArray<string> = [
  "/v1/chat/completions",
  "/v1/audio/transcriptions",
  "/v1/audio/translations",
  "/v1/embeddings",
];

export const OPENAI_UPSTREAM_BASE = "https://api.openai.com";
