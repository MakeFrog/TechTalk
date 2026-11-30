import {onRequest} from "firebase-functions/v2/https";
import {logger} from "firebase-functions/v2";
import axios from "axios";
import {
  ALLOWED_OPENAI_PATHS,
  OPENAI_KEY,
  OPENAI_UPSTREAM_BASE,
  REGION,
} from "./config";
import {authenticate, enforceRateLimit} from "./middleware";

const FORWARDED_RESPONSE_HEADERS = new Set([
  "content-type",
  "cache-control",
  "openai-model",
  "openai-organization",
  "openai-processing-ms",
  "openai-version",
  "x-request-id",
]);

const FORWARDED_REQUEST_HEADERS = new Set([
  "content-type",
  "accept",
  "accept-encoding",
  "openai-beta",
]);

export const openaiProxy = onRequest(
  {
    region: REGION,
    secrets: [OPENAI_KEY],
    cors: false,
    timeoutSeconds: 540,
    memory: "512MiB",
    concurrency: 40,
    maxInstances: 20,
  },
  async (req, res) => {
    if (req.method !== "POST") {
      res.status(405).json({error: {message: "Method not allowed"}});
      return;
    }

    const path = stripQueryString(req.path || req.url || "");
    if (!ALLOWED_OPENAI_PATHS.includes(path)) {
      res.status(404).json({error: {message: `Path not allowed: ${path}`}});
      return;
    }

    const auth = await authenticate(req, res);
    if (!auth) return;

    const allowed = await enforceRateLimit(auth.uid, res);
    if (!allowed) return;

    const upstreamHeaders: Record<string, string> = {
      authorization: `Bearer ${OPENAI_KEY.value()}`,
    };
    for (const [name, value] of Object.entries(req.headers)) {
      if (!FORWARDED_REQUEST_HEADERS.has(name.toLowerCase())) continue;
      if (typeof value === "string") upstreamHeaders[name] = value;
      else if (Array.isArray(value) && value.length > 0) {
        upstreamHeaders[name] = value[0];
      }
    }

    const upstreamUrl = `${OPENAI_UPSTREAM_BASE}${path}`;

    try {
      const upstream = await axios({
        method: "POST",
        url: upstreamUrl,
        data: req.rawBody,
        headers: upstreamHeaders,
        responseType: "stream",
        validateStatus: () => true,
        timeout: 530_000,
        maxBodyLength: 50 * 1024 * 1024,
        maxContentLength: 50 * 1024 * 1024,
      });

      if (upstream.status >= 400) {
        logger.warn("upstream.non_2xx", {
          uid: auth.uid,
          path,
          status: upstream.status,
        });
      }
      res.status(upstream.status);
      for (const [key, value] of Object.entries(upstream.headers)) {
        if (!FORWARDED_RESPONSE_HEADERS.has(key.toLowerCase())) continue;
        if (typeof value === "string") res.setHeader(key, value);
      }
      upstream.data.on("error", (err: Error) => {
        logger.error("Upstream stream error", {uid: auth.uid, err: err.message});
        if (!res.headersSent) {
          res.status(502).json({error: {message: "Upstream stream error"}});
        } else {
          res.end();
        }
      });
      upstream.data.pipe(res);
    } catch (e) {
      const err = e as Error;
      logger.error("Proxy request failed", {
        uid: auth.uid,
        path,
        message: err.message,
      });
      if (!res.headersSent) {
        res.status(502).json({error: {message: "Upstream request failed"}});
      } else {
        res.end();
      }
    }
  },
);

function stripQueryString(p: string): string {
  const i = p.indexOf("?");
  return i >= 0 ? p.slice(0, i) : p;
}
