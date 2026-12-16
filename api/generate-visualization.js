// Server-side proxy for Gemini image generation/editing — AI Studio's
// generation step. Keeps GEMINI_API_KEY out of the client bundle, same
// pattern as api/wall-detect.js (which handles room *analysis* only).

const { verifyRequestAuth } = require('./_supabaseAuth');
const credits = require('./_aiCredits');

// Tried in order; a busy or retired model falls through to the next one.
const GEMINI_IMAGE_MODELS = ['gemini-3.1-flash-image', 'gemini-2.5-flash-image', 'gemini-3-pro-image'];
const geminiUrl = (model) => `https://generativelanguage.googleapis.com/v1beta/models/${model}:generateContent`;
const MAX_IMAGE_LENGTH = 5_000_000;
const ALLOWED_ORIGINS = [
  'https://grazia-stones.vercel.app',
  'http://localhost:3000',
  'http://localhost:8080',
  'https://grazia-stones-git-main-raghavshah.vercel.app',
];

// Authenticated callers get the full limit; guests (intentional current
// product behaviour — see _supabaseAuth.js) get a tighter one. Generation
// is the heaviest/most expensive call in this app, so the guest cap here is
// the strictest of the two AI endpoints.
const RATE_LIMIT_WINDOW_MS = 60_000;
const RATE_LIMIT_MAX_AUTH = 15; // generation is heavier than analysis — tighter cap
const RATE_LIMIT_MAX_GUEST = 4;
const _rateLimitHits = new Map();

function _isRateLimited(key, max) {
  const now = Date.now();
  const hit = _rateLimitHits.get(key);
  if (!hit || now - hit.windowStart > RATE_LIMIT_WINDOW_MS) {
    _rateLimitHits.set(key, { windowStart: now, count: 1 });
    return false;
  }
  hit.count++;
  return hit.count > max;
}

// 4 variant angles and colorway recommendations
const VARIANT_PROMPTS = [
  'Palette 1 (Classic Original): Natural daylight illumination, true-to-life architectural perspective preserving original natural stone veining.',
  'Palette 2 (Warm Champagne Gold): Warm golden hour ambient lighting with soft amber and honey undertones accentuating the stone.',
  'Palette 3 (Noir Charcoal Dramatic): Moody, deep slate noir architectural accent lighting with high-contrast luxury drama.',
  'Palette 4 (Cool Bianco Mist): Ultra-crisp modern showroom illumination with pure silver-white clean marble aesthetics.',
];

function _buildPrompt({ stoneName, color, finish, variantIndex }) {
  const variant = VARIANT_PROMPTS[variantIndex % VARIANT_PROMPTS.length];
  return `You are editing a photo of a real room for an architectural visualization product.
Apply "${stoneName}" natural stone cladding${color ? ` in ${color}` : ''}${finish ? `, ${finish} finish` : ''} to the main wall in this photo.

RULES:
- Preserve the room's architecture, perspective, and camera angle exactly.
- Preserve all foreground objects, furniture, windows, doors, and existing decor — do not remove or move them.
- Apply the stone material ONLY to the intended wall surface.
- Keep lighting and shadows physically plausible for the room.
- ${variant}
- Output a photorealistic result, not a flat texture overlay.`;
}

// Gemini image models accept only these output ratios (generationConfig.imageConfig.aspectRatio).
const ASPECT_RATIOS = ['1:1', '2:3', '3:2', '3:4', '4:3', '4:5', '5:4', '9:16', '16:9', '21:9'];

// Pixel size of a base64 JPEG or PNG, read from its header; null if unknown.
function _imageSize(base64) {
  let buf;
  try {
    buf = Buffer.from(base64.slice(0, 200_000), 'base64');
  } catch {
    return null;
  }
  if (buf.length > 24 && buf.readUInt32BE(0) === 0x89504e47) {
    return { width: buf.readUInt32BE(16), height: buf.readUInt32BE(20) };
  }
  if (buf[0] !== 0xff || buf[1] !== 0xd8) return null;
  let i = 2;
  while (i + 9 < buf.length) {
    if (buf[i] !== 0xff) { i++; continue; }
    const marker = buf[i + 1];
    // SOF0..SOF15 except DHT (C4), JPG (C8) and DAC (CC) carry the frame size.
    if (marker >= 0xc0 && marker <= 0xcf && ![0xc4, 0xc8, 0xcc].includes(marker)) {
      return { height: buf.readUInt16BE(i + 5), width: buf.readUInt16BE(i + 7) };
    }
    i += 2 + buf.readUInt16BE(i + 2);
  }
  return null;
}

// The supported ratio closest to the room photo, so Gemini neither crops nor zooms it.
function _nearestAspect(size) {
  if (!size || !size.width || !size.height) return null;
  const target = Math.log(size.width / size.height);
  let best = null;
  for (const r of ASPECT_RATIOS) {
    const [w, h] = r.split(':').map(Number);
    const d = Math.abs(Math.log(w / h) - target);
    if (!best || d < best.d) best = { r, d };
  }
  return best.r;
}

// "size 300 × 300 mm, thickness 18 mm" / "60 x 120 cm" → piece width and height in mm.
function _pieceMm(spec) {
  if (typeof spec !== 'string') return null;
  const m = spec.match(/(\d+(?:\.\d+)?)\s*(mm|cm|in|ft)?\s*[x×*]\s*(\d+(?:\.\d+)?)\s*(mm|cm|in|ft)?/i);
  if (!m) return null;
  const unit = (m[4] || m[2] || 'mm').toLowerCase();
  const k = { mm: 1, cm: 10, in: 25.4, ft: 304.8 }[unit];
  const w = Math.round(Number(m[1]) * k);
  const h = Math.round(Number(m[3]) * k);
  return w >= 10 && h >= 10 && w <= 5000 && h <= 5000 ? { w, h } : null;
}

// Optional wall size the user typed: { width, height, unit: 'ft' | 'm' } → mm, or null.
function _wallMm(wall) {
  if (!wall || typeof wall !== 'object') return null;
  const k = wall.unit === 'm' ? 1000 : wall.unit === 'ft' ? 304.8 : null;
  const w = Number(wall.width), h = Number(wall.height);
  if (!k || !(w > 0) || !(h > 0)) return null;
  const mm = { w: Math.round(w * k), h: Math.round(h * k), label: `${w} × ${h} ${wall.unit}` };
  // 0.5 m to 60 m covers a niche to a building facade.
  return mm.w >= 500 && mm.h >= 500 && mm.w <= 60000 && mm.h <= 60000 ? mm : null;
}

// Used when the user supplies an actual photo of the material/design instead
// of picking a catalog stone by name — the two images are sent to Gemini
// together so the *real* uploaded texture is what gets applied, not a text
// guess at what "marble" or "granite" might look like.
function _buildCompositePrompt({ color, finish, designSpec, wallSize } = {}) {
  const colorInstruction = color ? `Adapt the material with a ${color} color tone/finish.` : '';
  const piece = _pieceMm(designSpec);
  const wall = _wallMm(wallSize);
  const scaleLines = [];
  if (piece) {
    scaleLines.push(
      `Render the stone pieces at real-world scale. Each piece is ${piece.w} mm by ${piece.h} mm. Typical door height is about 2100 mm, use doors, switches, windows and furniture in the photo as scale references. Do not enlarge the pattern. Show the correct number of pieces across the wall.`,
    );
  } else {
    scaleLines.push(
      'Render the material at real-world scale. Typical door height is about 2100 mm, use doors, switches, windows and furniture in the photo as scale references. Do not enlarge the pattern.',
    );
  }
  if (wall && piece) {
    const across = Math.max(1, Math.round(wall.w / piece.w));
    const up = Math.max(1, Math.round(wall.h / piece.h));
    scaleLines.push(
      `The wall in the photo is about ${wall.label} (${wall.w} mm wide by ${wall.h} mm high), so it holds roughly ${across} pieces across and ${up} pieces up.`,
    );
  } else if (wall) {
    scaleLines.push(`The wall in the photo is about ${wall.label} (${wall.w} mm wide by ${wall.h} mm high).`);
  } else {
    scaleLines.push('The wall size is not given: estimate it from the reference objects in the photo before placing the pieces.');
  }
  if (designSpec && !piece) scaleLines.push(`Product details: ${designSpec}.`);
  return `You are an expert architectural visualization AI and photorealistic inpainting engine.

You are given two images:
1. The FIRST image is a real photo of a wall: inside a room, or the outside of a building.
2. The SECOND image shows the real stone/tile cladding product. It may be a close-up, or a photo of the product already installed in a different room. Take ONLY the material, colour, relief and pattern from it. Do NOT copy its scale, camera distance or framing: the size of the pattern in the SECOND image says nothing about its size on the FIRST image's wall.

TASK: Inpaint the EXACT stone/tile material from the SECOND image ONLY onto the main vertical wall surface in the FIRST image.${colorInstruction ? ` ${colorInstruction}` : ''}

SCALE (most important):
${scaleLines.map((l) => `- ${l}`).join('\n')}

STRICT OCCLUSION & FOREGROUND PRESERVATION RULES:
1. PRESERVE ALL FURNITURE & FOREGROUND:
   - Accurately detect furniture, cushions, tables, plants, lighting fixtures, curtains, doors, windows, gates, railings, pipes, ceiling, floor and ground.
   - All foreground objects MUST remain 100% intact, crisp, and in front of the wall.
   - NEVER draw, paste, or bleed the stone texture over furniture, plants, doors, windows or frames.
2. WALL-ONLY SURFACE INPAINTING:
   - Replace ONLY the wall paint/plaster/brick behind and around those objects.
3. REALISTIC CONTACT LIGHTING & DEPTH:
   - Render natural ambient occlusion and subtle contact shadows where objects meet the wall and along corners.
   - Retain the existing light (downlights, window light or sunlight) so the stone looks physically installed.
4. KEEP THE PHOTO IDENTICAL EXCEPT THE WALL:
   - Do NOT regenerate, restyle, recolour, crop, zoom, or re-light the scene. Same camera angle, same framing, same objects, pixel for pixel outside the wall surface.
   - Do NOT add, remove, move or invent any object, person, text or logo.
   - Only the wall surface changes, and it must show the design from the SECOND image, not a similar-looking new design. Keep its joints and relief exactly as in the SECOND image.
5. Output a single pristine photorealistic photograph with the same resolution and aspect ratio as the FIRST image.`;
}

// No room photo: imagine the wall from the user's words ("a 10 x 10 ft living room wall") and
// clad it with the design from the reference photo, at the product's real piece size.
function _buildScenePrompt({ scene, designSpec, wallSize, color, finish } = {}) {
  const piece = _pieceMm(designSpec);
  const wall = _wallMm(wallSize) || { w: 3048, h: 3048, label: '10 × 10 ft' };
  const lines = [
    `The wall is ${wall.label} (${wall.w} mm wide by ${wall.h} mm high). Frame it straight on, the whole wall visible, with a sofa, door or plant at true size beside it so the scale reads.`,
  ];
  if (piece) {
    const across = Math.max(1, Math.round(wall.w / piece.w));
    const up = Math.max(1, Math.round(wall.h / piece.h));
    lines.push(`Each piece is ${piece.w} mm by ${piece.h} mm, so the wall shows about ${across} pieces across and ${up} pieces up. Do not enlarge the pattern into big blocks.`);
  } else {
    lines.push('Show the material at its real-world size; do not enlarge the pattern into big blocks.');
    if (designSpec) lines.push(`Product details: ${designSpec}.`);
  }
  if (color) lines.push(`Colour tone: ${color}.`);
  if (finish) lines.push(`Finish: ${finish}.`);
  return `You are an architectural visualization engine. Create ONE photorealistic photograph.

SCENE (the customer's own words; they may be English, Hindi or Hinglish, understand them): ${scene}

The image you are given shows a real stone/tile cladding product. Take ONLY its material, colour, relief and joint pattern; do not copy its camera distance or framing. Clad the main wall of the scene with exactly that design, not a similar-looking new one.

SCALE (most important):
${lines.map((l) => `- ${l}`).join('\n')}

Natural, physically plausible light with soft shadows in the relief. No text, logos or people.`;
}

// AI Wall Visualizer: the app lays the design out itself at true scale (each piece one copy of the product,
// joints drawn, edge pieces cut) and sends that finished wall face. Gemini only builds the room around it, so
// the size and the piece count stay what the numbers say.
function _buildWallLayoutPrompt({ scene, designSpec, wallSize } = {}) {
  const piece = _pieceMm(designSpec);
  const wall = _wallMm(wallSize) || { w: 3048, h: 3048, label: '10 × 10 ft' };
  const grid = piece
    ? `, made of ${Math.ceil(wall.w / piece.w)} pieces across and ${Math.ceil(wall.h / piece.h)} pieces up, each ${piece.w} × ${piece.h} mm`
    : '';
  return `You are an architectural visualization engine. Create ONE photorealistic photograph.

SCENE (the customer's own words; they may be English, Hindi or Hinglish, understand them): ${scene}

The image you are given is the FINISHED WALL FACE, already laid out at true scale: it is exactly ${wall.label} (${wall.w} mm wide by ${wall.h} mm high)${grid}.

RULES (most important):
- Use this exact wall face as the main wall of the room, seen straight on, filling that wall from edge to edge and floor to ceiling.
- Keep it exactly as given: the same pieces, the same joint lines, the same number of pieces across and up, the same pattern and colours. Do not re-tile, resize, enlarge, crop, mirror or redesign any piece, and do not add a border, frieze or extra strip.
- Build the room around it at the same scale: a door is about 2100 mm high and a sofa seat about 450 mm high, so the wall clearly reads as ${wall.label}.

Natural, physically plausible light with soft shadows in the relief. No text, logos or people.`;
}

module.exports = async function handler(req, res) {
  const rawOrigin = req.headers.origin || req.headers.referer || '';
  let originValue = '';
  try {
    originValue = new URL(rawOrigin).origin;
  } catch {
    originValue = '';
  }
  // Only this project's own Vercel URLs (prod + previews), not every *.vercel.app site.
  const isVercel = /^https:\/\/grazia-stones(-[a-z0-9-]+)?\.vercel\.app$/.test(originValue);
  const isLocal = originValue.startsWith('http://localhost:') || originValue.startsWith('http://127.0.0.1:');
  const originAllowed = !originValue || isVercel || isLocal || ALLOWED_ORIGINS.includes(originValue);

  if (originAllowed) {
    res.setHeader('Access-Control-Allow-Origin', originValue || '*');
    res.setHeader('Vary', 'Origin');
  }
  res.setHeader('Access-Control-Allow-Methods', 'POST, OPTIONS');
  res.setHeader('Access-Control-Allow-Headers', 'Content-Type, Authorization');

  if (req.method === 'OPTIONS') {
    res.status(204).end();
    return;
  }
  if (req.method !== 'POST') {
    res.status(405).json({ error: 'Method not allowed' });
    return;
  }
  if (!originAllowed) {
    res.status(403).json({ error: 'Forbidden' });
    return;
  }

  const t0 = Date.now();
  const auth = await verifyRequestAuth(req);
  const tAuth = Date.now();
  if (auth.invalid) {
    res.status(401).json({ error: 'Invalid or expired session' });
    return;
  }

  // Generation is the expensive call, so it needs a real account: renders are
  // counted per user against their plan (see _aiCredits.js / ai_plan_limits).
  if (!auth.authenticated) {
    res.status(401).json({ error: 'Please log in to use AI Studio', code: 'login_required' });
    return;
  }

  const ip = req.headers['x-forwarded-for']?.split(',')[0]?.trim() || req.socket?.remoteAddress || 'unknown';
  const rateLimitKey = auth.authenticated ? `user:${auth.userId}` : `guest:${ip}`;
  const rateLimitMax = auth.authenticated ? RATE_LIMIT_MAX_AUTH : RATE_LIMIT_MAX_GUEST;
  if (_isRateLimited(rateLimitKey, rateLimitMax)) {
    res.status(429).json({ error: 'Too many requests' });
    return;
  }

  const apiKey = (process.env.GEMINI_API_KEY || '').trim();
  if (!apiKey) {
    res.status(503).json({ error: 'GEMINI_API_KEY not configured' });
    return;
  }

  const body = req.body || {};
  const { image, designImage, variantIndex, designSpec, wallSize } = body;
  // Free text goes into the image prompt: strings only, short.
  const short = (v) => (typeof v === 'string' ? v.slice(0, 80) : undefined);
  const stoneName = short(body.stoneName);
  const color = short(body.color);
  const finish = short(body.finish);
  // Scene mode: no room photo, the wall is imagined from text (3D Wall Visualizer, Aarna).
  const scene = typeof body.scene === 'string' ? body.scene.trim().slice(0, 300) : '';
  const sceneMode = !image && scene.length > 0;
  if (sceneMode) {
    if (typeof designImage !== 'string' || !designImage.startsWith('data:image/')) {
      res.status(400).json({ error: 'designImage is required when there is no room photo' });
      return;
    }
  } else if (!image || typeof image !== 'string' || !image.startsWith('data:image/')) {
    res.status(400).json({ error: 'image must be a data:image/... base64 URL' });
    return;
  }
  if (!sceneMode && image.length > MAX_IMAGE_LENGTH) {
    res.status(413).json({ error: 'Image too large' });
    return;
  }
  // Either a catalog stone name (existing flow) or an actual photo of the
  // material (designImage — the simple "upload your own design" flow) is
  // required. Without one of the two, Gemini has nothing to apply.
  const hasDesignImage = typeof designImage === 'string' && designImage.startsWith('data:image/');
  if (!hasDesignImage && (!stoneName || typeof stoneName !== 'string')) {
    res.status(400).json({ error: 'Either stoneName or designImage is required' });
    return;
  }
  if (hasDesignImage && designImage.length > MAX_IMAGE_LENGTH) {
    res.status(413).json({ error: 'designImage too large' });
    return;
  }
  const variant = Number.isInteger(variantIndex) ? variantIndex : 0;

  const [, mimeType, base64Data] = sceneMode ? [] : image.match(/^data:(image\/[a-zA-Z+]+);base64,(.+)$/) || [];
  if (!sceneMode && !base64Data) {
    res.status(400).json({ error: 'Malformed image data URL' });
    return;
  }

  let designMimeType, designBase64Data;
  if (hasDesignImage) {
    [, designMimeType, designBase64Data] = designImage.match(/^data:(image\/[a-zA-Z+]+);base64,(.+)$/) || [];
    if (!designBase64Data) {
      res.status(400).json({ error: 'Malformed designImage data URL' });
      return;
    }
  }

  let spent;
  try {
    spent = await credits.consume(auth.userId);
  } catch (err) {
    console.error('[generate-visualization] credits unavailable', err.message);
    res.status(503).json({ error: 'AI credits are not available right now', code: 'credits_unavailable' });
    return;
  }
  if (!spent.ok) {
    // 402 opens the paywall in new builds; the legacy keys keep old builds' message working.
    res.status(402).json({
      error:
        spent.reason === 'daily_limit'
          ? 'You have used all your AI renders for today. Try again tomorrow or upgrade your plan.'
          : 'You have used all your AI renders for this month. Upgrade to Plus or Pro for more.',
      code: spent.reason,
      usage: spent.usage,
      creditsRemaining: spent.usage.creditsRemaining,
      dailyRemaining: spent.usage.dailyRemaining,
    });
    return;
  }
  const tCredits = Date.now();
  const refundCredit = () => credits.refund(auth.userId).catch((e) => console.error('[generate-visualization] refund failed', e.message));
  let usedModel = null;
  // Started before the response is sent and awaited after it, so it adds no latency; never throws.
  const logUsage = (ok, usageMetadata) =>
    credits.logUsage({ userId: auth.userId, kind: 'render', model: usedModel, usageMetadata, ok });

  try {
    const safeSpec = typeof designSpec === 'string' ? designSpec.slice(0, 200) : '';
    const prompt = sceneMode
      ? body.wallLayout === true
        ? _buildWallLayoutPrompt({ scene, designSpec: safeSpec, wallSize })
        : _buildScenePrompt({ scene, designSpec: safeSpec, wallSize, color, finish })
      : hasDesignImage
      ? _buildCompositePrompt({ color, finish, designSpec: safeSpec, wallSize })
      : _buildPrompt({ stoneName, color, finish, variantIndex: variant });

    const requestParts = sceneMode
      ? [
          { text: prompt },
          { inline_data: { mime_type: designMimeType, data: designBase64Data } },
        ]
      : hasDesignImage
      ? [
          { text: prompt },
          { inline_data: { mime_type: mimeType, data: base64Data } },
          { inline_data: { mime_type: designMimeType, data: designBase64Data } },
        ]
      : [
          { text: prompt },
          { inline_data: { mime_type: mimeType, data: base64Data } },
        ];

    // Image only: the app never shows the text part, and skipping it saves output tokens and time.
    // A model that rejects image-only (400) is asked once more the old way, TEXT + IMAGE.
    // Lock the output to the room photo's shape so the wall is not cropped or zoomed (scale drift).
    const aspectRatio = sceneMode ? '4:3' : _nearestAspect(_imageSize(base64Data));
    const makeBody = (responseModalities, withAspect = true) =>
      JSON.stringify({
        contents: [{ parts: requestParts }],
        generationConfig: {
          responseModalities,
          ...(aspectRatio && withAspect ? { imageConfig: { aspectRatio } } : {}),
        },
      });
    const imageOnlyBody = makeBody(['IMAGE']);
    let geminiRes;
    for (const model of GEMINI_IMAGE_MODELS) {
      usedModel = model;
      let networkError = false;
      // A model that rejects imageConfig or image-only (400) is asked once more the old way.
      // Without an aspect ratio the no-aspect retry would be the same request again, so it is skipped.
      for (const body of [imageOnlyBody, ...(aspectRatio ? [makeBody(['IMAGE'], false)] : []), null]) {
        try {
          geminiRes = await fetch(geminiUrl(model), {
            method: 'POST',
            headers: { 'Content-Type': 'application/json', 'x-goog-api-key': apiKey },
            body: body || makeBody(['TEXT', 'IMAGE']),
            // Image generation can hang; bound each model so three tries still fit the function budget.
            signal: AbortSignal.timeout(60_000),
          });
        } catch (_) {
          networkError = true;
          break; // network blip or timeout: try the next model
        }
        if (geminiRes.status !== 400) break;
      }
      if (networkError) continue;
      if (geminiRes.ok || ![404, 429, 500, 503].includes(geminiRes.status)) break;
    }

    if (!geminiRes) {
      const logged = logUsage(false);
      await refundCredit();
      res.status(504).json({ error: 'The AI render took too long. Please try again.' });
      await logged;
      return;
    }
    if (!geminiRes.ok) {
      const errText = await geminiRes.text().catch(() => '');
      const logged = logUsage(false);
      await refundCredit();
      // Quota exhaustion is a 429 for the client too, so it shows the real reason instead of a generic failure.
      const status = geminiRes.status === 429 ? 429 : 502;
      const message = geminiRes.status === 429
        ? 'AI render quota is used up for now. Please try again later.'
        : `AI render failed (upstream ${geminiRes.status}). Please try again.`;
      // Upstream text can name the Google project or quota; keep it in the server log only.
      console.error('[generate-visualization] upstream', geminiRes.status, errText.slice(0, 300));
      res.status(status).json({ error: message });
      await logged;
      return;
    }

    const result = await geminiRes.json();
    // Stage timings (ms) for Vercel logs; no user data.
    console.log('[generate-visualization] timing', JSON.stringify({
      auth: tAuth - t0, credits: tCredits - tAuth, gemini: Date.now() - tCredits, model: usedModel,
    }));
    const parts = result?.candidates?.[0]?.content?.parts || [];
    const imagePart = parts.find((p) => p.inline_data || p.inlineData);
    const inline = imagePart?.inline_data || imagePart?.inlineData;

    if (!inline?.data) {
      const logged = logUsage(false, result?.usageMetadata);
      await refundCredit();
      res.status(502).json({ error: 'Gemini did not return an image' });
      await logged;
      return;
    }

    const logged = logUsage(true, result?.usageMetadata);

    res.status(200).json({
      resultImage: `data:${inline.mime_type || inline.mimeType || 'image/png'};base64,${inline.data}`,
      variantIndex: variant,
      usage: spent.usage,
      creditsRemaining: spent.usage.creditsRemaining,
      dailyRemaining: spent.usage.dailyRemaining,
    });
    await logged;
  } catch (err) {
    await refundCredit();
    console.error('[generate-visualization] failed', err.message);
    res.status(500).json({ error: 'Generation failed. Please try again.' });
  }
};

// For tests and the before/after script: no I/O.
module.exports._internals = { _imageSize, _nearestAspect, _pieceMm, _wallMm, _buildCompositePrompt, _buildWallLayoutPrompt };
