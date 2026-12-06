/** @jsxImportSource @opentui/solid */
import { Plugin } from "@opencode/plugin/tui";
import { For, Show, createMemo, createSignal } from "solid-js";

type LoadedSkill = { id: string; name: string };

function text(value: unknown): string | undefined {
  return typeof value === "string" && value.trim().length > 0
    ? value.trim()
    : undefined;
}

function skill(id: unknown, name: unknown): LoadedSkill | undefined {
  const skillID = text(id) ?? text(name);
  if (!skillID) return undefined;
  return { id: skillID, name: text(name) ?? skillID };
}

// OpenCode 2 records a loaded skill in three ways: a completed `skill` tool
// call of the model (input `id`, metadata `name`), a skill that the user
// invoked directly (a `skill` message), and a skill attached to a prompt.
function messageSkills(message: unknown): LoadedSkill[] {
  if (!message || typeof message !== "object") return [];
  const info = message as {
    type?: unknown;
    skill?: unknown;
    name?: unknown;
    skills?: unknown;
    content?: unknown;
  };

  if (info.type === "skill") {
    const loaded = skill(info.skill, info.name);
    return loaded ? [loaded] : [];
  }

  if (info.type === "user" && Array.isArray(info.skills)) {
    return info.skills.flatMap((attachment: { id?: unknown; name?: unknown }) => skill(attachment?.id, attachment?.name) ?? []);
  }

  if (info.type === "assistant" && Array.isArray(info.content)) {
    return info.content.flatMap(
      (part: {
        type?: unknown;
        name?: unknown;
        state?: { status?: unknown; input?: { id?: unknown }; metadata?: { name?: unknown } };
      }) =>
        part?.type === "tool" && part.name === "skill" && part.state?.status === "completed"
          ? (skill(part.state.input?.id, part.state.metadata?.name) ?? [])
          : [],
    );
  }

  return [];
}

function loadedSkillNames(context: Plugin.Context, sessionID: string): string[] {
  const seen = new Set<string>();
  const names: string[] = [];

  for (const message of context.data.session.message.list(sessionID)) {
    for (const loaded of messageSkills(message)) {
      if (seen.has(loaded.id)) continue;

      seen.add(loaded.id);
      names.push(loaded.name);
    }
  }

  return names;
}

function SkillsSidebarContent(props: { context: Plugin.Context; sessionID: string }) {
  const [open, setOpen] = createSignal(true);
  const theme = () => props.context.theme;
  const names = createMemo(() => loadedSkillNames(props.context, props.sessionID));

  return (
    <Show when={names().length > 0}>
      <box>
        <box flexDirection="row" gap={1} onMouseDown={() => names().length > 2 && setOpen((value) => !value)}>
          <Show when={names().length > 2}>
            <text fg={theme().text.base}>{open() ? "▼" : "▶"}</text>
          </Show>
          <text fg={theme().text.base}>
            <b>Skills</b>
          </text>
        </box>
        <Show when={names().length <= 2 || open()}>
          <For each={names()}>
            {(name) => (
              <text fg={theme().text.muted} wrapMode="none">
                {name}
              </text>
            )}
          </For>
        </Show>
      </box>
    </Show>
  );
}

export default Plugin.define({
  id: "skills-sidebar",
  setup(context) {
    return context.ui.slot({
      append: "sidebar.content",
      render: (input) => <SkillsSidebarContent context={context} sessionID={input.sessionID} />,
    });
  },
});
