import type { IconName } from "../components/ui/AppIcon.vue"
import type { MessageKey } from "../i18n/index.ts"

// The sections of a project, as listed in the navigation and named in the
// header's breadcrumb. `also` lists the routes shown inside the section.
export interface ProjectSection {
  name: string
  label: MessageKey
  icon: IconName
  also?: string[]
  ownerOnly?: boolean
}

export const projectSections: ProjectSection[] = [
  {
    name: "changes",
    label: "navigation.changes",
    icon: "flag",
    // A board is its change's, and is opened from the change's page.
    also: ["change", "board", "board-change", "board-list", "board-list-change", "task"],
  },
  { name: "members", label: "navigation.members", icon: "group" },
  { name: "agents", label: "navigation.agents", icon: "robot" },
  { name: "project-settings", label: "navigation.projectSettings", icon: "settings", ownerOnly: true },
]

export function sectionOf(routeName: unknown): ProjectSection | null {
  const name = String(routeName)
  return projectSections.find((section) => section.name === name || section.also?.includes(name)) ?? null
}
