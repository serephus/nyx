import { Plugin } from "@opencode/plugin"
import { SideTask } from "./rpc.ts"

type ModelRef = { providerID: string; id: string; variant?: string }

let counter = 0

function parseModel(raw: unknown): ModelRef | undefined {
  if (typeof raw === "string") {
    const slash = raw.indexOf("/")
    if (slash <= 0 || slash === raw.length - 1) return undefined
    return { providerID: raw.slice(0, slash), id: raw.slice(slash + 1) }
  }
  if (raw && typeof raw === "object") {
    const wrapper = raw as Record<string, unknown>
    const model =
      wrapper.data && typeof wrapper.data === "object"
        ? (wrapper.data as Record<string, unknown>)
        : wrapper
    const providerID = model.providerID
    const id = model.id ?? model.modelID
    if (typeof providerID === "string" && typeof id === "string") {
      return {
        providerID,
        id,
        variant: typeof model.variant === "string" ? model.variant : undefined,
      }
    }
  }
  return undefined
}

function buildPrompt(context: string, text: string) {
  const trimmed = context.trim()
  if (!trimmed) return text
  return `${trimmed}\n\n---\n\n${text}`
}

export default Plugin.define({
  id: "side-task",
  async setup(ctx) {
    const predefinedContext =
      typeof ctx.options.context === "string" ? ctx.options.context : ""
    const fixedModel = parseModel(ctx.options.model)

    const registration = await ctx.rpc.register(SideTask, {})

    const run = async (sessionID: string, prompt: string) => {
      const id = `${Date.now()}-${++counter}`
      try {
        let model = fixedModel
        if (!model) {
          const session = await ctx.session.get({ sessionID })
          model = parseModel(session.model)
        }
        if (!model) {
          model = parseModel(await ctx.model.default())
        }
        if (!model) {
          throw new Error("No model selected for the session")
        }

        const result = await ctx.experimental.generate.text({
          model,
          prompt: buildPrompt(predefinedContext, prompt),
        })

        await registration.events.emit("completed", {
          id,
          sessionID,
          prompt,
          text: result.text,
        })
      } catch (error) {
        const message = error instanceof Error ? error.message : String(error)
        await registration.events
          .emit("failed", { id, sessionID, prompt, error: message })
          .catch((emitError) => {
            console.error("side-task: failed to emit failure event", emitError)
          })
      }
    }

    await ctx.session.hook("prompt", (event) => {
      const prompt = event.prompt.text?.trim()
      if (!prompt) return

      void (async () => {
        try {
          const session = await ctx.session.get({ sessionID: event.sessionID })
          // Only run for top-level sessions, not subagent/child sessions.
          if (session.parentID) return
        } catch {
          // If the session cannot be read, skip the side task rather than
          // failing prompt admission.
          return
        }
        await run(event.sessionID, prompt)
      })().catch((error) => {
        console.error("side-task: failed", error)
      })
    })
  },
})
