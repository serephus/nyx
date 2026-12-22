import { Rpc } from "@opencode/plugin/rpc"

export const SideTask = Rpc.define({
  id: "side-task",
  methods: {},
  events: {
    completed: {
      schema: {
        type: "object",
        properties: {
          id: { type: "string" },
          sessionID: { type: "string" },
          prompt: { type: "string" },
          text: { type: "string" },
        },
        required: ["id", "sessionID", "prompt", "text"],
        additionalProperties: false,
      },
    },
    failed: {
      schema: {
        type: "object",
        properties: {
          id: { type: "string" },
          sessionID: { type: "string" },
          prompt: { type: "string" },
          error: { type: "string" },
        },
        required: ["id", "sessionID", "prompt", "error"],
        additionalProperties: false,
      },
    },
  },
})
