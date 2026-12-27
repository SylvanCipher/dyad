/**
 * Visible product branding.
 *
 * Internal identifiers (the dyad:// protocol, package name, data folders and
 * upstream Dyad Pro links) are intentionally not renamed.
 */
export const BRAND = {
  name: "Cipher",
} as const;

/** Subtitle shown under the home-screen headline. */
export const HOME_SUBTITLE = `Describe your idea. ${BRAND.name} will turn it into a working app.`;

/**
 * Model Cipher selects on a fresh install: the flagship model of OpenAI in the
 * model catalogue that ships with this build (GPT 6.3 Astra). It needs an
 * OpenAI API key or a connected ChatGPT subscription. Users can pick any other
 * model, or Auto, in the model picker at any time.
 */
export const DEFAULT_MODEL = {
  provider: "openai",
  name: "gpt-6.3-astra",
} as const;
