import { Rpc } from "@opencode/plugin/rpc"

const emptyInput = {
  type: "object",
  additionalProperties: false,
} as const

const emptyOutput = {
  type: "object",
  additionalProperties: false,
} as const

export const PromptReview = Rpc.define({
  id: "prompt-review",
  methods: {
    ready: {
      input: emptyInput,
      output: emptyOutput,
    },
    unready: {
      input: emptyInput,
      output: emptyOutput,
    },
    resolve: {
      input: {
        type: "object",
        properties: {
          id: { type: "string" },
          text: { type: "string" },
        },
        required: ["id", "text"],
        additionalProperties: false,
      },
      output: emptyOutput,
    },
  },
  events: {
    review: {
      schema: {
        type: "object",
        properties: {
          id: { type: "string" },
          sessionID: { type: "string" },
          original: { type: "string" },
          rephrased: { type: "string" },
          notes: { type: "string" },
        },
        required: ["id", "sessionID", "original", "rephrased", "notes"],
        additionalProperties: false,
      },
    },
    resolved: {
      schema: {
        type: "object",
        properties: {
          id: { type: "string" },
        },
        required: ["id"],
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
