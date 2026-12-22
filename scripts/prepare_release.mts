// Bumps the package versions, writes the release notes to a file, then commits the release.
// Usage: node scripts/prepare_release.mts [--force] <version> <notes-file>
// --force continues when pull request changelogs have errors or warnings.
// The Publish workflow tags the release when the release/<version> pull request is merged.
import { execFile } from "node:child_process";
import fs from "node:fs/promises";
import path from "node:path";
import { promisify } from "node:util";
import { generateReleaseNotes } from "./pr_to_changelog.mts";

const root = path.resolve(import.meta.dirname, "..");
const versionPattern = /^\d+\.\d+\.\d+(-[0-9A-Za-z.-]+)?$/;

async function git(...args: string[]) {
	return (await promisify(execFile)("git", args, { cwd: root, encoding: "utf8" })).stdout;
}

export function setPackageVersion(text: string, version: string) {
	const pattern = /^([ \t]*"version":[ \t]*)"[^"]*"/m;
	if (!pattern.test(text)) {
		throw new Error("No version field found");
	}
	return text.replace(pattern, `$1"${version}"`);
}

/** Paths of the package.json files to release, relative to the repository root. */
export async function packageFiles() {
	const files: string[] = [];
	for (const entry of await fs.readdir(root, { withFileTypes: true })) {
		const file = path.join(entry.name, "package.json");
		if (
			entry.isDirectory() && entry.name.startsWith("exp_")
			&& await fs.stat(path.join(root, file)).catch(() => null)
		) {
			files.push(file);
		}
	}
	return files;
}

/** pnpm publish skips versions that are already on npm without failing. */
async function checkUnpublished(files: string[], version: string) {
	for (const file of files) {
		const { name } = JSON.parse(await fs.readFile(path.join(root, file), "utf8"));
		const response = await fetch(`https://registry.npmjs.org/${name.replace("/", "%2f")}/${version}`);
		if (response.ok) {
			throw new Error(`${name}@${version} is already on npm`);
		}
		if (response.status !== 404) {
			throw new Error(`npm replied with ${response.status} ${response.statusText} for ${name}@${version}`);
		}
	}
}

async function main() {
	const args = process.argv.slice(2);
	const force = args.includes("--force");
	const [version, notesFile, ...rest] = args.filter(arg => arg !== "--force");
	if (!version || !notesFile || rest.length || !versionPattern.test(version)) {
		console.error("Usage: node scripts/prepare_release.mts [--force] <version> <notes-file>, e.g. 7.1.0 notes.md");
		process.exitCode = 1;
		return;
	}
	if (await git("status", "--porcelain", "--untracked-files=no")) {
		throw new Error("Working tree has uncommitted changes");
	}
	if (await git("tag", "--list", version)) {
		throw new Error(`Tag ${version} already exists`);
	}
	const files = await packageFiles();
	await checkUnpublished(files, version);

	// Done first so a GitHub API failure leaves the working tree untouched.
	const notes = await generateReleaseNotes();
	for (const problem of notes.problems) {
		console.warn(problem);
	}
	if (notes.problems.length && !force) {
		throw new Error(
			`Found ${notes.problems.length} changelog problem(s) in merged pull requests. ` +
			"Fix the pull request descriptions and run it again, or pass --force to continue anyway."
		);
	}
	await fs.writeFile(notesFile, `${notes.github.trim()}\n`);

	for (const file of files) {
		const filePath = path.join(root, file);
		await fs.writeFile(filePath, setPackageVersion(await fs.readFile(filePath, "utf8"), version));
	}
	await git("add", ...files);
	await git("commit", "--quiet", "-m", `Prepare ${version}`);

	console.log();
	console.log(`Committed "Prepare ${version}". Nothing was pushed.`);
	console.log("Review it with: git show --stat HEAD");
}

if (import.meta.main) {
	main().catch(err => {
		console.error(err.message ?? err);
		process.exitCode = 1;
	});
}
