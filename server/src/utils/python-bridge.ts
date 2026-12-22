import { spawn } from "node:child_process";
import { once } from "node:events";

interface RunPythonOptions {
  timeoutMs?: number;
}

export async function runPythonCode(
  code: string,
  input: unknown,
  options: RunPythonOptions = {},
): Promise<string> {
  const runner = process.env.WASI_PYTHON;
  if (!runner) throw new Error("The isolated Python runner is required");

  const child = spawn(runner, ["-c", code], { env: {} });
  const closed = once(child, "close");
  let stdout = "";
  let stderr = "";
  let timedOut = false;
  const timer = options.timeoutMs
    ? setTimeout(() => {
        timedOut = true;
        child.kill("SIGKILL");
      }, options.timeoutMs)
    : undefined;

  child.stdout.on("data", (chunk) => { stdout += chunk; });
  child.stderr.on("data", (chunk) => { stderr += chunk; });
  child.stdin.on("error", () => child.kill());
  child.stdin.end(input === undefined ? undefined : JSON.stringify(input));

  try {
    const [status] = await closed;
    if (timedOut) throw new Error(`Python process timed out after ${options.timeoutMs}ms`);
    if (status !== 0) throw new Error(`Python exited with code ${status}: ${stderr || stdout}`);
    return stdout;
  } finally {
    clearTimeout(timer);
  }
}

