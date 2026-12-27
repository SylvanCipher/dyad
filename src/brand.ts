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
