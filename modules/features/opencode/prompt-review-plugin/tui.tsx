import { Plugin, usePlugin } from "@opencode/plugin/tui"
import { useTerminalDimensions } from "@opentui/solid"
import type { ScrollBoxRenderable, TextareaRenderable } from "@opentui/core"
import { Show, createSignal } from "solid-js"
import { PromptReview } from "./rpc.ts"

type Review = {
  id: string
  sessionID: string
  original: string
  rephrased: string
  notes: string
}

type Choice = "original" | "rephrased"
type Mode = "select" | "edit"
type ReviewOutcome = { text: string; submit: boolean }

function ReviewDialog(props: { review: Review; onDone: (text: string) => void }) {
  const context = usePlugin()
  const dimensions = useTerminalDimensions()
  const initial: Choice = props.review.rephrased.trim() ? "rephrased" : "original"
  const [choice, setChoice] = createSignal<Choice>(initial)
  const [mode, setMode] = createSignal<Mode>("select")
  const [originalText, setOriginalText] = createSignal(props.review.original)
  const [rephrasedText, setRephrasedText] = createSignal(
    props.review.rephrased.trim() ? props.review.rephrased : props.review.original,
  )
  let textarea: TextareaRenderable | undefined
  let scroll: ScrollBoxRenderable | undefined

  const selectedText = () =>
    choice() === "original" ? originalText() : rephrasedText()
  const setSelectedText = (text: string) => {
    if (choice() === "original") setOriginalText(text)
    else setRephrasedText(text)
  }

  const previewHeight = () => Math.max(6, Math.min(22, dimensions().height - 14))
  const editHeight = () => Math.max(6, Math.min(18, dimensions().height - 12))
  const pageSize = () => Math.max(1, (scroll?.height ?? 10) - 2)

  const scrollBy = (amount: number) => scroll?.scrollBy(amount)

  const saveEdit = () => {
    if (textarea && !textarea.isDestroyed) setSelectedText(textarea.plainText)
  }

  const submit = (text: string) => {
    if (!text.trim()) {
      context.ui.toast.show({ message: "Prompt cannot be empty", variant: "warning" })
      return
    }
    props.onDone(text)
  }

  const switchChoice = (next: Choice) => {
    setChoice(next)
    scroll?.scrollTo(0)
  }

  context.keymap.layer(() => ({
    mode: "modal",
    priority: 10,
    enabled: () => mode() === "select",
    commands: [
      {
        bind: "escape",
        run: () => props.onDone(props.review.original),
      },
      {
        bind: "tab",
        run: () => switchChoice(choice() === "original" ? "rephrased" : "original"),
      },
      { bind: "left", run: () => switchChoice("original") },
      { bind: "right", run: () => switchChoice("rephrased") },
      { bind: "1", run: () => switchChoice("original") },
      { bind: "2", run: () => switchChoice("rephrased") },
      { bind: "return", run: () => submit(selectedText()) },
      {
        bind: "e",
        run: () => {
          saveEdit()
          setMode("edit")
        },
      },
      { bind: "up", run: () => scrollBy(-1) },
      { bind: "k", run: () => scrollBy(-1) },
      { bind: "down", run: () => scrollBy(1) },
      { bind: "j", run: () => scrollBy(1) },
      { bind: "pageup", run: () => scrollBy(-pageSize()) },
      { bind: "pagedown", run: () => scrollBy(pageSize()) },
      { bind: "space", run: () => scrollBy(pageSize()) },
      { bind: "home", run: () => scroll?.scrollTo(0) },
      { bind: "end", run: () => scroll && scroll.scrollTo(scroll.scrollHeight) },
    ],
  }))

  context.keymap.layer(() => ({
    mode: "modal",
    priority: 10,
    enabled: () => mode() === "edit",
    commands: [
      {
        bind: "escape",
        run: () => {
          saveEdit()
          textarea = undefined
          setMode("select")
        },
      },
      {
        bind: "ctrl+s",
        run: () => submit(textarea?.plainText ?? selectedText()),
      },
      {
        bind: "ctrl+return",
        run: () => submit(textarea?.plainText ?? selectedText()),
      },
      {
        bind: "meta+return",
        run: () => submit(textarea?.plainText ?? selectedText()),
      },
    ],
  }))

  return (
    <box flexDirection="column" padding={1} gap={1} width="100%">
      <box flexDirection="row" justifyContent="space-between" gap={2}>
        <text fg={context.theme.text.base}>
          <b>{mode() === "edit" ? "Edit prompt" : "Choose prompt to send"}</b>
        </text>
        <text fg={context.theme.text.muted}>
          {mode() === "edit"
            ? "Ctrl+S / Ctrl+Enter send · Esc back"
            : "Tab/←/→ switch · Enter send · e edit · Esc original"}
        </text>
      </box>

      <Show when={mode() === "select"}>
        <box flexDirection="row" gap={2}>
          <text
            fg={choice() === "original" ? context.theme.text.base : context.theme.text.muted}
          >
            {choice() === "original" ? "● Original" : "○ Original"}
          </text>
          <text
            fg={choice() === "rephrased" ? context.theme.text.base : context.theme.text.muted}
          >
            {choice() === "rephrased" ? "● Rephrased" : "○ Rephrased"}
          </text>
        </box>
        <scrollbox
          ref={(element: ScrollBoxRenderable) => (scroll = element)}
          maxHeight={previewHeight()}
          scrollY
          stickyStart="top"
          viewportCulling={false}
        >
          <box flexDirection="column" gap={1}>
            <text fg={context.theme.text.base} wrapMode="word">
              {selectedText()}
            </text>
            <Show when={choice() === "rephrased" && props.review.notes.trim()}>
              <box flexDirection="column" gap={0}>
                <text fg={context.theme.text.muted}>
                  <b>Suggestions &amp; notes</b>
                </text>
                <text fg={context.theme.text.muted} wrapMode="word">
                  {props.review.notes}
                </text>
              </box>
            </Show>
          </box>
        </scrollbox>
      </Show>

      <Show when={mode() === "edit"}>
        <textarea
          ref={(element: TextareaRenderable) => {
            textarea = element
            setTimeout(() => {
              if (!element || element.isDestroyed) return
              element.gotoLineEnd()
              element.focus()
            }, 1)
          }}
          width="100%"
          height={editHeight()}
          initialValue={selectedText()}
          placeholder="Prompt"
          textColor={context.theme.text.base}
          focusedTextColor={context.theme.text.base}
          cursorColor={context.theme.text.base}
          wrapMode="word"
        />
      </Show>
    </box>
  )
}

export default Plugin.define({
  id: "prompt-review.tui",
  setup(context) {
    const promptReview = context.client.rpc(PromptReview)
    const directory =
      context.location?.directory ?? context.data.location.default().directory
    const location = { location: { directory } }

    let disposed = false
    let registered = false
    const register = async () => {
      for (let attempt = 0; attempt < 10 && !disposed; attempt++) {
        try {
          await promptReview.ready({}, location)
          registered = true
          return
        } catch (error) {
          if (attempt === 9) console.error("prompt-review: failed to register TUI", error)
          await new Promise((resolve) => setTimeout(resolve, 500))
        }
      }
    }
    void register()

    const pendingReviews = new Set<string>()
    const resolvedReviews = new Set<string>()
    const activeReviews = new Map<string, () => void>()

    const isCurrentSession = (sessionID: string) => {
      const route = context.ui.router.current()
      return route.type === "session" && route.sessionID === sessionID
    }

    const showReview = (review: Review): Promise<ReviewOutcome | undefined> => {
      if (resolvedReviews.delete(review.id)) {
        pendingReviews.delete(review.id)
        return Promise.resolve(undefined)
      }
      return new Promise<ReviewOutcome>((resolve) => {
        let settled = false
        const finish = (text: string, submit: boolean) => {
          if (settled) return
          settled = true
          activeReviews.delete(review.id)
          pendingReviews.delete(review.id)
          context.ui.dialog.clear()
          resolve({ text, submit })
        }
        activeReviews.set(review.id, () => finish(review.original, false))
        context.ui.dialog.show(
          () => <ReviewDialog review={review} onDone={(text) => finish(text, true)} />,
          () => finish(review.original, true),
        )
        context.ui.dialog.set({ size: "xlarge", centered: true })
      })
    }

    let queue = Promise.resolve()
    const enqueue = (review: Review, reviewDirectory: string) => {
      const reviewLocation = { location: { directory: reviewDirectory } }
      queue = queue
        .then(async () => {
          const outcome = await showReview(review).catch((error) => {
            console.error("prompt-review: failed to show prompt dialog", error)
            return { text: review.original, submit: true }
          })
          if (!outcome?.submit) return
          await promptReview.resolve({ id: review.id, text: outcome.text }, reviewLocation)
        })
        .catch((error) =>
          console.error("prompt-review: failed to resolve prompt review", error),
        )
    }

    const sameLocation = (target: string) => {
      const current = context.location?.directory ?? directory
      return !current || current === target
    }

    const stopReview = promptReview.events.on("review", (event) => {
      if (!sameLocation(event.location.directory)) return
      if (!isCurrentSession(event.data.sessionID)) return
      pendingReviews.add(event.data.id)
      enqueue(event.data, event.location.directory)
    })

    const stopResolved = promptReview.events.on("resolved", (event) => {
      if (!sameLocation(event.location.directory)) return
      const { id } = event.data
      const close = activeReviews.get(id)
      if (close) {
        close()
        return
      }
      if (pendingReviews.has(id)) resolvedReviews.add(id)
    })

    const stopFailed = promptReview.events.on("failed", (event) => {
      if (!sameLocation(event.location.directory)) return
      if (!isCurrentSession(event.data.sessionID)) return
      context.ui.toast.show({
        title: "Rephrase failed",
        message: event.data.error,
        variant: "error",
      })
    })

    return () => {
      disposed = true
      stopReview()
      stopResolved()
      stopFailed()
      if (!registered) return
      void promptReview.unready({}, location).catch((error) => {
        console.error("prompt-review: failed to unregister TUI", error)
      })
    }
  },
})
