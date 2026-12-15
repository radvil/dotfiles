// Validate every component manifest.jsonc in this repo.
//
// The dotfiles-installer (separate repo) is the runtime consumer
// and validates with a fuller Zod schema; this standalone subset
// exists so CI can catch broken manifests without depending on
// that repo: JSONC parses, required fields present, config
// sources exist, distro tags are from the installer's known set.
//
// Usage (from repo root):  deno run -A validate-manifests.ts
import { parse } from "jsr:@std/jsonc@1.0.2/parse";
import { join } from "jsr:@std/path@1.1.1/join";

const ALLOWED_TAGS = new Set(["nobara", "fedora", "arch", "cachyos", "*"]);
const errors: string[] = [];
let checked = 0;

async function exists(path: string): Promise<boolean> {
  try {
    await Deno.stat(path);
    return true;
  } catch {
    return false;
  }
}

for await (const entry of Deno.readDir(".")) {
  if (!entry.isDirectory || entry.name.startsWith(".")) continue;
  const manifestPath = join(entry.name, "manifest.jsonc");
  if (!(await exists(manifestPath))) continue;
  checked++;

  const fail = (msg: string) => errors.push(`${manifestPath}: ${msg}`);

  let manifest: Record<string, unknown>;
  try {
    manifest = parse(await Deno.readTextFile(manifestPath)) as Record<
      string,
      unknown
    >;
  } catch (err) {
    fail(`JSONC parse error: ${err instanceof Error ? err.message : err}`);
    continue;
  }

  if (typeof manifest.name !== "string" || !manifest.name) {
    fail("missing or non-string 'name'");
  }

  const builds = manifest.builds as Record<string, unknown> | undefined;
  if (builds) {
    for (const [distro, cmds] of Object.entries(builds)) {
      if (!ALLOWED_TAGS.has(distro)) fail(`unknown builds distro '${distro}'`);
      if (!Array.isArray(cmds) || !cmds.every((c) => typeof c === "string")) {
        fail(`builds.${distro} must be an array of strings`);
      }
    }
  }

  const configs = manifest.configs as Record<string, unknown>[] | undefined;
  if (configs) {
    for (const config of configs) {
      const from = config.from as string;
      const to = config.to as string;
      if (typeof from !== "string" || typeof to !== "string") {
        fail("config entry missing string 'from'/'to'");
        continue;
      }
      if (config.method !== "symlink" && config.method !== "copy") {
        fail(`config '${from}': method must be symlink|copy`);
      }
      const tags = (config.tags as string[] | undefined) ?? ["*"];
      for (const tag of tags) {
        if (!ALLOWED_TAGS.has(tag)) fail(`config '${from}': unknown tag '${tag}'`);
      }
      if (!(await exists(join(entry.name, from)))) {
        fail(`config '${from}': source does not exist`);
      }
    }
  }
}

if (errors.length > 0) {
  for (const e of errors) console.error(`ERROR ${e}`);
  console.error(`\n${errors.length} manifest error(s) in ${checked} manifests`);
  Deno.exit(1);
}

console.log(`OK ${checked} manifests valid`);
