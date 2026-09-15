import assert from "node:assert/strict";
import { existsSync, readFileSync, readdirSync } from "node:fs";
import { extname, join, relative } from "node:path";

const root = new URL("../", import.meta.url).pathname;
const pageCandidates = ["src/app/page.tsx","src/app/page.jsx","src/app/page.js","app/page.tsx","app/page.jsx","app/page.js"].map((p) => join(root,p));
assert.ok(pageCandidates.some(existsSync), "Expected a Next.js root page in app/ or src/app/.");

function files(dir) {
  if (!existsSync(dir)) return [];
  return readdirSync(dir,{withFileTypes:true}).flatMap((entry) => {
    const path=join(dir,entry.name);
    if (entry.isDirectory()) return files(path);
    return [".js",".jsx",".ts",".tsx",".json",".md"].includes(extname(entry.name)) ? [path] : [];
  });
}
const appFiles=[...files(join(root,"src")),...files(join(root,"app"))];
assert.ok(appFiles.length, "Expected application source files.");
const corpus=appFiles.map((f)=>readFileSync(f,"utf8")).join("\n").toLowerCase();
const capabilities={
  SOP:/\bsop(s)?\b|standard operating procedure/,
  drift:/\bdrift\b|deviation/,
  evidence:/\bevidence\b|source material/,
  ownership:/\bowner(ship)?\b|assignee/,
  severity:/\bseverity\b|critical|high risk/,
  status:/\bstatus\b|triage|review|resolved/,
};
for (const [name,pattern] of Object.entries(capabilities)) assert.match(corpus,pattern,`Expected source to represent ${name}.`);

const manifests=[".next/server/app-paths-manifest.json",".next/server/pages-manifest.json"].map((p)=>join(root,p));
const manifestPath=manifests.find(existsSync);
assert.ok(manifestPath,"Expected a Next.js route manifest after npm run build.");
const manifest=JSON.parse(readFileSync(manifestPath,"utf8"));
assert.ok(Object.keys(manifest).some((route)=>route==="/"||route==="/page"),"Expected the build to emit the root route.");

const suspicious=[/sk_live_[a-z0-9]+/i,/service_role\s*[:=]\s*["'][^"']+["']/i,/-----BEGIN (RSA |EC )?PRIVATE KEY-----/,/\b(?:todo|lorem ipsum)\b/i];
for (const file of appFiles) {
  const value=readFileSync(file,"utf8");
  for (const pattern of suspicious) assert.doesNotMatch(value,pattern,`Suspicious content in ${relative(root,file)}.`);
}
console.log(`Demo contract passed: ${appFiles.length} source files and root route verified.`);

assert.match(corpus,/role=["']switch["']/, "Expected accessible switch semantics.");
assert.match(corpus,/aria-checked/, "Expected toggles to expose checked state.");
assert.match(corpus,/aria-label/, "Expected labeled controls.");
