import { Plugin, usePlugin } from "@opencode/plugin/tui"
import { useKeyboard, useTerminalDimensions } from "@opentui/solid"
import type { ScrollBoxRenderable } from "@opentui/core"
import { SideTask } from "./rpc.ts"

function AnswerDialog(props: { title: string; message: string }) {
  const context = usePlugin()
  const dimensions = useTerminalDimensions()
  let scroll: ScrollBoxRenderable | undefined

  const pageSize = () => Math.max(1, (scroll?.height ?? 10) - 2)
  const maxHeight = () => Math.max(6, dimensions().height - 10)

  useKeyboard((key) => {
    if (key.name === "escape") {
      context.ui.dialog.clear()
      return
    }
    if (key.name === "up" || key.name === "k") scroll?.scrollBy(-1)
    else if (key.name === "down" || key.name === "j") scroll?.scrollBy(1)
    else if (key.name === "pageup") scroll?.scrollBy(-pageSize())
    else if (key.name === "pagedown" || key.name === "space") scroll?.scrollBy(pageSize())
    else if (key.name === "home") scroll?.scrollTo(0)
    else if (key.name === "end" && scroll) scroll.scrollTo(scroll.scrollHeight)
  })

  return (
    <box flexDirection="column" padding={1} gap={1} width="100%">
      <box flexDirection="row" justifyContent="space-between" gap={2}>
        <text fg={context.theme.text.base}>
          <b>{props.title}</b>
        </text>
        <text fg={context.theme.text.muted}>Esc close · ↑/↓ PgUp/PgDn scroll</text>
      </box>
      <scrollbox
        ref={(element: ScrollBoxRenderable) => (scroll = element)}
        maxHeight={maxHeight()}
        scrollY
        stickyStart="top"
        viewportCulling={false}
      >
        <text fg={context.theme.text.base} wrapMode="word">
          {props.message}
        </text>
      </scrollbox>
    </box>
  )
}

export default Plugin.define({
  id: "side-task.tui",
  setup(context) {
    const sideTask = context.client.rpc(SideTask)

    const show = (title: string, message: string) =>
      new Promise<void>((resolve) => {
        context.ui.dialog.show(
          () => <AnswerDialog title={title} message={message} />,
          () => resolve(),
        )
        context.ui.dialog.set({ size: "xlarge", centered: true })
      })

    let queue = Promise.resolve()
    const enqueue = (title: string, message: string) => {
      queue = queue
        .then(() => show(title, message))
        .catch((error) => console.error("side-task: failed to show dialog", error))
    }

    const sameLocation = (directory: string) => {
      const current = context.location?.directory
      return !current || current === directory
    }

    const stopCompleted = sideTask.events.on("completed", (event) => {
      if (!sameLocation(event.location.directory)) return
      enqueue("Rephrased prompt & notes", event.data.text || "(empty response)")
    })

    const stopFailed = sideTask.events.on("failed", (event) => {
      if (!sameLocation(event.location.directory)) return
      enqueue("Rephrase failed", event.data.error)
    })

    return () => {
      stopCompleted()
      stopFailed()
    }
  },
})
