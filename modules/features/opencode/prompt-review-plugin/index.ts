import { Plugin } from "@opencode/plugin"
import { PromptReview } from "./rpc.ts"

type ModelRef = { providerID: string; id: string; variant?: string }
type PendingReview = { finish: (text: string, notify?: boolean) => void }

const REVIEW_TIMEOUT = 5 * 60_000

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

function parseReview(raw: string) {
  const text = raw
    .replace(/\r\n/g, "\n")
    .trim()
    .replace(/^```[^\n]*\n([\s\S]*?)\n```$/, "$1")
    .trim()
  const heading = (label: string) =>
    new RegExp(
      `(?:^|\\n)[ \\t]*(?:#+[ \\t]*)?(?:\\d+[.)][ \\t]*)?(?:\\*\\*)?${label}[ \\t]*(?::[ \\t]*)?(?:\\*\\*)?[ \\t]*(?::[ \\t]*)?\\n?`,
      "i",
    )

  const notesHeading = heading("Suggestions & notes")
  const promptMatch = heading("Rephrased prompt").exec(text)
  if (!promptMatch) {
    const notesMatch = notesHeading.exec(text)
    if (notesMatch) {
      return {
        rephrased: text.slice(0, notesMatch.index).trim() || text,
        notes: text.slice(notesMatch.index + notesMatch[0].length).trim(),
      }
    }
    return { rephrased: text, notes: "" }
  }

  const afterPrompt = promptMatch.index + promptMatch[0].length
  const rest = text.slice(afterPrompt)
  const notesMatch = notesHeading.exec(rest)
  if (!notesMatch) return { rephrased: rest.trim() || text, notes: "" }

  const rephrased = rest.slice(0, notesMatch.index).trim()
  const notes = rest.slice(notesMatch.index + notesMatch[0].length).trim()
  return { rephrased: rephrased || text, notes }
}

function remapMentions(prompt: Record<string, unknown>, text: string) {
  for (const key of ["files", "agents", "skills"]) {
    const items = prompt[key]
    if (!Array.isArray(items)) continue
    for (const item of items) {
      if (!item || typeof item !== "object") continue
      const attachment = item as Record<string, unknown>
      const mention = attachment.mention
      if (!mention || typeof mention !== "object") continue
      const record = mention as Record<string, unknown>
      const mentionText = typeof record.text === "string" ? record.text : ""
      const start = mentionText ? text.indexOf(mentionText) : -1
      if (start === -1) {
        delete attachment.mention
        continue
      }
      record.start = start
      record.end = start + mentionText.length
    }
  }
}

export default Plugin.define({
  id: "prompt-review",
  async setup(ctx) {
    const predefinedContext =
      typeof ctx.options.context === "string" ? ctx.options.context : ""
    const fixedModel = parseModel(ctx.options.model)
    const pending = new Map<string, PendingReview>()
    let tuiCount = 0

    const hasTui = () => tuiCount > 0

    const registration = await ctx.rpc.register(PromptReview, {
      ready: async () => {
        tuiCount += 1
        return {}
      },
      unready: async () => {
        tuiCount = Math.max(0, tuiCount - 1)
        return {}
      },
      resolve: async (input) => {
        const { id, text } = input as { id: string; text: string }
        pending.get(id)?.finish(text)
        return {}
      },
    })

    const review = async (sessionID: string, original: string) => {
      if (!hasTui()) return original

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
          prompt: buildPrompt(predefinedContext, original),
        })

        if (!hasTui()) return original
        const parsed = parseReview(result.text)
        const rephrased = parsed.rephrased.trim() || original

        return await new Promise<string>((resolve) => {
          let settled = false
          let timer: ReturnType<typeof setTimeout> | undefined
          const finish = (text: string, notify = true) => {
            if (settled) return
            settled = true
            if (timer !== undefined) clearTimeout(timer)
            pending.delete(id)
            if (notify) {
              void registration.events
                .emit("resolved", { id })
                .catch((error) => {
                  console.error("prompt-review: failed to emit resolution", error)
                })
            }
            resolve(text.trim() ? text : original)
          }
          timer = setTimeout(() => finish(original), REVIEW_TIMEOUT)
          pending.set(id, { finish })
          void registration.events
            .emit("review", {
              id,
              sessionID,
              original,
              rephrased,
              notes: parsed.notes,
            })
            .catch((error) => {
              console.error("prompt-review: failed to emit review", error)
              finish(original)
            })
        })
      } catch (error) {
        const message = error instanceof Error ? error.message : String(error)
        console.error("prompt-review: failed", error)
        if (hasTui()) {
          await registration.events
            .emit("failed", { id, sessionID, prompt: original, error: message })
            .catch((emitError) => {
              console.error("prompt-review: failed to emit failure event", emitError)
            })
        }
        return original
      }
    }

    await ctx.session.hook("prompt", async (event) => {
      const original = event.prompt.text ?? ""
      if (!original.trim()) return

      try {
        const session = await ctx.session.get({ sessionID: event.sessionID })
        // Only run for top-level sessions, not subagent/child sessions.
        if (session.parentID) return
      } catch {
        // If the session cannot be read, skip the side task rather than
        // failing prompt admission.
        return
      }

      const chosen = await review(event.sessionID, original)
      if (chosen === original) return

      event.prompt.text = chosen
      remapMentions(event.prompt as unknown as Record<string, unknown>, chosen)
    })

    return () => {
      for (const waiter of pending.values()) waiter.finish("", false)
      pending.clear()
    }
  },
})
