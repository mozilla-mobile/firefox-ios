/**
 * Wraps a value in an array: arrays pass through, null/undefined become [].
 * @param {unknown} value
 * @returns {unknown[]}
 */
const toArray = (value) => [].concat(value ?? []);

/**
 * Parses all JSON-LD blocks on the page.
 * @returns {object[]}
 */
const parseJSONLD = () => {
  const scripts = document.querySelectorAll(`script[type="application/ld+json" i]`);
  const parsed = [];

  for (const script of scripts) {
    try {
      const data = JSON.parse(script.textContent.trim());
      parsed.push(...toArray(data));
    } catch {
      // Silently skip malformed JSON-LD blocks
    }
  }

  return parsed;
};

/**
 * Finds the first JSON-LD node of a given @type on the page.
 * - Scans all <script type="application/ld+json">
 * - Parses JSON safely (ignores broken blocks).
 * - Unwraps @graph arrays so nested items are discoverable.
 * @param {string} ofType - The target schema.org @type (e.g., "Recipe").
 * @returns {object|null}
 */
const findJSONLD = (ofType) => {
  const nodes = parseJSONLD().flatMap(entry =>
    Array.isArray(entry?.["@graph"]) ? entry["@graph"] : [entry]
  );

  const isType = node => toArray(node?.["@type"]).includes(ofType);

  return nodes.find(isType) ?? null;
};

/**
 * Remove specific top-level fields from a JSON-LD object.
 * Shallow only — nested objects/arrays are not traversed.
 * @param {object|null} json
 * @param {string[]} fields
 * @returns {object|null}
 */
const stripJSONLDFields = (json, fields = []) => {
  if (!json) return null;
  return Object.fromEntries(
    Object.entries(json).filter(([key]) => !fields.includes(key))
  );
};

/**
 * Find and return a cleaned Recipe object from the current page.
 * @returns {object|null}
 * For more context on the schema, see https://schema.org/Recipe
 */
export const findRecipeJSONLD = () => {
  const recipe = findJSONLD("Recipe");
  if (!recipe) return null;
  return stripJSONLDFields(recipe, ["name", "dateCreated", "dateModified", "datePublished", "review"]);
};

/**
 * Checks whether a schema.org Boolean represents false.
 * @param {unknown} value
 * @returns {boolean}
 */
const isSchemaFalse = (value) => {
  if (value === false) return true;
  if (typeof value !== "string") return false;
  return ["false", "http://schema.org/false", "https://schema.org/false"].includes(value.toLowerCase());
};

/**
 * Checks whether the page declares gated content in JSON-LD.
 * @returns {boolean}
 */
export const isGatedJSONLD = () =>
  parseJSONLD()
    .flatMap(entry => [entry, ...toArray(entry?.["@graph"])])
    .flatMap(node => [node, ...toArray(node?.hasPart)])
    .some(part => isSchemaFalse(part?.isAccessibleForFree));