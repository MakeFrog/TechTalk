import * as admin from "firebase-admin";
import {logger} from "firebase-functions/v2";
import type {Request} from "firebase-functions/v2/https";
import type {Response} from "express";
import {RATE_LIMIT_PER_DAY, RATE_LIMIT_PER_HOUR} from "./config";

export interface AuthContext {
  uid: string;
}

const APP_CHECK_HEADER = "x-firebase-appcheck";
const AUTH_HEADER = "authorization";

export async function authenticate(
  req: Request,
  res: Response,
): Promise<AuthContext | null> {
  const appCheckToken = readHeader(req, APP_CHECK_HEADER);
  if (!appCheckToken) {
    logger.warn("auth.missing_app_check", {
      userAgent: req.header("user-agent"),
    });
    res.status(401).json({error: {message: "Missing App Check token"}});
    return null;
  }
  try {
    await admin.appCheck().verifyToken(appCheckToken, {consume: false});
  } catch (e) {
    const err = e as Error;
    logger.warn("auth.invalid_app_check", {message: err.message});
    res.status(401).json({error: {message: "Invalid App Check token"}});
    return null;
  }

  const authHeader = readHeader(req, AUTH_HEADER);
  if (!authHeader || !authHeader.toLowerCase().startsWith("bearer ")) {
    logger.warn("auth.missing_bearer", {hasHeader: Boolean(authHeader)});
    res.status(401).json({error: {message: "Missing Authorization bearer"}});
    return null;
  }
  const idToken = authHeader.slice("bearer ".length).trim();
  try {
    const decoded = await admin.auth().verifyIdToken(idToken);
    return {uid: decoded.uid};
  } catch (e) {
    const err = e as Error;
    logger.warn("auth.invalid_id_token", {
      message: err.message,
      tokenLength: idToken.length,
    });
    res.status(401).json({error: {message: "Invalid Firebase ID token"}});
    return null;
  }
}

function readHeader(req: Request, name: string): string | null {
  const raw = req.headers[name];
  if (Array.isArray(raw)) return raw[0] ?? null;
  return typeof raw === "string" ? raw : null;
}

export async function enforceRateLimit(
  uid: string,
  res: Response,
): Promise<boolean> {
  const now = new Date();
  const isoDay = now.toISOString().slice(0, 10);
  const isoHour = now.toISOString().slice(0, 13);
  const db = admin.firestore();
  const hourRef = db.collection("aiUsage").doc(`${uid}_h_${isoHour}`);
  const dayRef = db.collection("aiUsage").doc(`${uid}_d_${isoDay}`);

  const allowed = await db.runTransaction(async (t) => {
    const [hourSnap, daySnap] = await Promise.all([
      t.get(hourRef),
      t.get(dayRef),
    ]);
    const hourCount = (hourSnap.data()?.count ?? 0) + 1;
    const dayCount = (daySnap.data()?.count ?? 0) + 1;
    if (hourCount > RATE_LIMIT_PER_HOUR) return false;
    if (dayCount > RATE_LIMIT_PER_DAY) return false;
    t.set(
      hourRef,
      {count: hourCount, uid, window: "hour", updatedAt: now},
      {merge: true},
    );
    t.set(
      dayRef,
      {count: dayCount, uid, window: "day", updatedAt: now},
      {merge: true},
    );
    return true;
  });

  if (!allowed) {
    res.status(429).json({
      error: {
        message: "Rate limit exceeded. Try again later.",
        type: "rate_limit",
      },
    });
  }
  return allowed;
}
