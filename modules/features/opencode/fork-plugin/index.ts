import { Plugin } from "@opencode/plugin"
import { execFile } from "node:child_process"
import { promisify } from "node:util"

const run = promisify(execFile)

type Branch = { label?: string; instruction: string }

async function forkSession(sessionID: string, before: string | null) {
  const args = [
    "api",
    "session.fork",
    "--param",
    `sessionID=${sessionID}`,
    "--data",
    JSON.stringify({ before }),
  ]

  const { stdout } = await run("opencode", args)
  const parsed = JSON.parse(stdout)
  return (parsed.data ?? parsed) as { id: string }
}

function lastAssistantText(messages: any[]) {
  for (let i = messages.length - 1; i >= 0; i--) {
    const message = messages[i]
    if (message.type !== "assistant") continue

    return (message.content ?? [])
      .filter((part: any) => part.type === "text")
      .map((part: any) => part.text)
      .join("\n")
  }
  return ""
}

export default Plugin.define({
  id: "fork-tool",
  async setup(ctx) {
    const finishBranch = async (label: string | undefined, sessionID: string) => {
      try {
        await ctx.session.wait({ sessionID })
        const session = await ctx.session.get({ sessionID })
        const messages = await ctx.session.context({ sessionID })
        return {
          label,
          sessionID,
          status: session.outcome ?? "completed",
          result: lastAssistantText(messages as any[]),
        }
      } catch (error) {
        return {
          label,
          sessionID,
          status: "failed",
          error: error instanceof Error ? error.message : String(error),
        }
      }
    }

    const wakeWhenBranchesFinish = async (
      parentSessionID: string,
      started: Array<{ label?: string; sessionID: string }>,
    ) => {
      const results = await Promise.all(
        started.map((branch) => finishBranch(branch.label, branch.sessionID)),
      )
      const report = results
        .map((branch) => {
          const heading = `### ${branch.label ?? "branch"} (${branch.sessionID})`
          if ("error" in branch) return `${heading}\nFailed: ${branch.error}`
          return `${heading}\nStatus: ${branch.status}\n\n${branch.result}`
        })
        .join("\n\n")

      await ctx.session.synthetic({
        sessionID: parentSessionID,
        description: "Fork branches completed",
        text: `All forked branches have finished.\n\n${report}`,
        resume: true,
        metadata: {
          forkBranches: results.map(({ label, sessionID, status }) => ({
            label: label ?? "branch",
            sessionID,
            status,
          })),
        },
      })
    }

    await ctx.tool.transform((editor) => {
      editor.add({
        name: "fork",
        description:
          "Fork the current session into one or more independent branches and run a different instruction in each branch. With wait false, returns immediately and wakes this session with the branch results when all branches finish.",
        input: {
          type: "object",
          properties: {
            branches: {
              type: "array",
              minItems: 1,
              items: {
                type: "object",
                properties: {
                  label: { type: "string" },
                  instruction: { type: "string" },
                },
                required: ["instruction"],
                additionalProperties: false,
              },
            },
            before: {
              type: "string",
              description: "Optional message ID to fork history before.",
            },
            fullHistory: {
              type: "boolean",
              description:
                "Copy the complete history instead of stopping before the current assistant turn.",
            },
            wait: {
              type: "boolean",
              description:
                "Wait for each branch to finish and return its final text. If false, return immediately and wake this session when all branches finish.",
            },
          },
          required: ["branches"],
          additionalProperties: false,
        },
        execute: async (rawInput, context) => {
          const input = rawInput as {
            branches: Branch[]
            before?: string
            fullHistory?: boolean
            wait?: boolean
          }

          // Default: branch from before the current assistant turn, so the fork
          // does not include the in-progress fork tool call itself.
          const before = input.fullHistory
            ? null
            : (input.before ?? context.messageID)

          const started = await Promise.all(
            input.branches.map(async (branch) => {
              const child = await forkSession(context.sessionID, before)

              await ctx.session.update({
                sessionID: child.id,
                title: branch.label ? `fork: ${branch.label}` : "fork",
              })

              await ctx.session.prompt({
                sessionID: child.id,
                text: branch.instruction,
              })

              return {
                label: branch.label,
                sessionID: child.id,
              }
            }),
          )

          if (!input.wait) {
            // Forked sessions do not notify their source session like subagent
            // children do. Keep watching them after returning and synthesize a
            // completion message so the source session wakes up.
            void wakeWhenBranchesFinish(context.sessionID, started).catch(
              (error) => {
                console.error("fork-tool: failed to wake source session", error)
              },
            )
            return {
              content: JSON.stringify(
                started.map((branch) => ({
                  ...branch,
                  status: "started",
                })),
                null,
                2,
              ),
            }
          }

          const results = await Promise.all(
            started.map((branch) =>
              finishBranch(branch.label, branch.sessionID),
            ),
          )

          return { content: JSON.stringify(results, null, 2) }
        },
      })
    })
  },
})
