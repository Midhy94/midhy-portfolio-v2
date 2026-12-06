# Phase 4 — Backoffice Design System (`ADMIN_DESIGN_SYSTEM.md`)

## 1. Visual Direction: Linear × Notion × Shadcn

While the public portfolio expresses warm oyster editorial paper (`#F6F5F2`), Newsreader serif elegance, WebGL atmosphere, and organic tilt physics, **the Backoffice must behave like a precision workbench**:

- **Linear**: High signal-to-noise hierarchy, razor-sharp `1px` borders, subtle neutral surface steps, crisp monospace shortcuts/IDs, zero decorative fluff.
- **Notion**: Calm long-form block writing ergonomics for case study chapters, inline property rails (`Facts`, `Tags`, `Visibility`), effortless reordering.
- **Shadcn**: Functional accessible primitives (keyboard-complete selects, dialogs, tabs, popovers, comboboxes, focus-visible rings, clear status badges).

**Explicit Exclusions**:
- No WebGL canvases, gradients, glow cursors, glassmorphism blurs, rounded polaroid tilts, or AI sparkle icons inside `/admin/*`.

---

## 2. Dependency Evaluation: `shadcn-vue` + Tailwind vs Existing `lucide-vue-next`

Before installing anything in future phases, here is the strict technical compatibility audit against this repo (`Vue 3.5.13`, `Vite 6.2`, `TypeScript 5.7`, `Sass 1.85`):

| Package / Option | Compatibility with Repo | Pros | Cons / Risks | Recommendation |
|---|---|---|---|---|
| **`lucide-vue-next` (`^1.0.0`)** | **Already installed** | Consistent thin 1.75px stroke icons; zero CSS engine dependency; already tree-shaken cleanly in build. | None. | **Use directly** across all admin chrome, nav, media & block actions. |
| **`shadcn-vue` (Full CLI setup)** | Requires installing **Tailwind CSS v4 (`@tailwindcss/vite`)** + **`reka-ui`** + `clsx` + `tailwind-merge` + `class-variance-authority`. | Instant high-craft Linear/Shadcn primitives, Radix-grade ARIA accessibility, copy-own components. | Installing Tailwind globally with `@import "tailwindcss";` injects Tailwind CSS Preflight reset, which **can conflict with existing unlayered public SCSS resets** (`_reset.scss` / `_global.scss`) unless strictly wrapped with `@import "tailwindcss" source("../admin")` / cascade layers cleanly! Also increases CSS & package surface. | **Conditional Option A**: Use **Tailwind v4 strictly scoped to `src/admin/` + `reka-ui` primitives** (`shadcn-vue` pattern WITHOUT global Preflight leakage into public SCSS), OR **Option B**: Install **only `reka-ui`** (~zero CSS conflict!) + crisp SCSS utility tokens using existing Sass compiler (`_admin-tokens.scss`). |

**Senior Architect Recommendation**:
- Keep **`lucide-vue-next`** (already installed).
- Install **`reka-ui`** (the official Vue headless accessibility engine powering `shadcn-vue` — provides ARIA-compliant Dialog, Tabs, Switch, Select, DropdownMenu, Tooltip, Combobox with zero forced styling!) paired with **our own clean scoped `src/admin/components/ui/*` components styled via Sass + CSS variables (`--adm-*`)**.
- *Why this wins cleanly*: Zero risk of Tailwind Preflight breaking public portfolio styles (`_global.scss`), minimal dependency footprint (`reka-ui` only vs full Tailwind + plugin chain), native alignment with existing Sass pipeline, and 100% control over Linear-grade monochrome tokens! *(Final choice offered in `IMPLEMENTATION_ROADMAP.md` for user confirmation.)*

---

## 3. Monochromatic Design Tokens (Scoped to `.admin-shell`)

All admin styles live strictly inside `.admin-shell` (`data-admin-theme="light" | "dark"`) so public `:root` `--color-*` tokens never collide.

### 3.1 Light Theme (`#FAFAFA` / `#FFFFFF` Technical Studio — Default)
| Token | Hex / Value | Usage |
|---|---|---|
| `--adm-bg` | `#FAFAFA` | Main workspace canvas |
| `--adm-surface` | `#FFFFFF` | Cards, panels, tables, editor sheets |
| `--adm-surface-subtle` | `#F4F4F5` | Sidebar chrome, muted hover rows, table headers |
| `--adm-border` | `#E4E4E7` | Crisp `1px` keylines & table dividers |
| `--adm-border-strong` | `#D4D4D8` | Focusable input resting borders |
| `--adm-text` | `#09090B` | Primary headings & field labels (`~19:1` contrast) |
| `--adm-text-muted` | `#52525B` | Secondary text, column headers (`~7.4:1` AA+) |
| `--adm-text-subtle` | `#71717A` | Hints, timestamps, line counts (`~4.8:1` AA) |
| `--adm-accent` | `#18181B` | Primary action fill (Linear monochrome solid ink button) |
| `--adm-accent-fg` | `#FAFAFA` | Primary button text |
| `--adm-focus` | `#18181B` | High-visibility `2px` `:focus-visible` ring + `2px` offset |

### 3.2 Dark Theme (`#09090B` / `#111113` Linear Night)
| Token | Hex / Value | Usage |
|---|---|---|
| `--adm-bg` | `#09090B` | Main dark workspace canvas |
| `--adm-surface` | `#111113` | Editor cards, panels, dialogs |
| `--adm-surface-subtle` | `#18181B` | Sidebar, hover row wash, table head |
| `--adm-border` | `#27272A` | Clean hairline dividers |
| `--adm-border-strong` | `#3F3F46` | Form input borders |
| `--adm-text` | `#FAFAFA` | Primary text |
| `--adm-text-muted` | `#A1A1AA` | Secondary text (`~7.5:1` contrast) |
| `--adm-text-subtle` | `#71717A` | Metadata (`4.5:1` on `#09090B`) |
| `--adm-accent` | `#FAFAFA` | Primary CTA button (inverted clean monochrome) |
| `--adm-accent-fg` | `#09090B` | Primary CTA text |

### 3.3 Semantic Status Accents (Strictly Functional — Badges & Alerts Only)
| Semantic Role | Light Surface / Text | Dark Surface / Text | Usage |
|---|---|---|---|
| **Published / Active** | `#ECFDF5` / `#065F46` | `#052E16` / `#34D399` | Live item badge |
| **Draft / Unpublished** | `#FEF3C7` / `#92400E` | `#451A03` / `#FBBF24` | Pending draft / dirty delta indicator |
| **Destructive / Error** | `#FEF2F2` / `#B91C1C` | `#450A0A` / `#F87171` | Validation errors & delete confirm |
| **Archived / Hidden** | `#F4F4F5` / `#52525B` | `#27272A` / `#A1A1AA` | Disabled section or archived pin |

---

## 4. Typography & Spatial Scale

- **UI Sans**: `'Plus Jakarta Sans', -apple-system, BlinkMacSystemFont, 'Inter', sans-serif` (already loaded via `index.html` — zero extra font network cost!).
- **Monospace Metadata / Keys / Slugs**: `ui-monospace, SFMono-Regular, Menlo, Monaco, Consolas, monospace` (tabular numerals enforced on counts, timestamps, metrics).
- **Optional Editor Serif Preview**: `'Newsreader', serif` ONLY inside live preview containers so headline proportions match production accurately.
- **Scale & Sizing**:
  - Page title: `20px`–`22px` (`1.25rem–1.375rem`), weight `600`, tracking `-0.02em`.
  - Section heading: `15px` (`0.9375rem`), weight `600`.
  - Body / Form inputs: `14px` desktop (`16px` mobile inputs to avoid iOS zoom), line-height `1.5`.
  - Table cells / Meta labels: `13px` / `12px` uppercase tracked labels (`0.06em`).
  - Layout Grid: Collapsible left sidebar (`240px` expanded / `64px` icon rail / slide-over drawer `< 960px`), sticky `52px` top command bar, comfortable `max-width: 1120px` content column with generous whitespace (`24px`–`32px` outer padding, `16px`–`24px` vertical stack spacing).

---

## 5. Core Reusable Admin UI Primitives (`src/admin/components/ui/`)

Every primitive must obey strict accessibility (`WCAG 2.1 AA`), keyboard operation, and complete 4-state handling (**Loading**, **Empty**, **Success**, **Error**):

1. **`AdmButton`**: Variants `primary`, `secondary`, `ghost`, `danger`; sizes `sm` (`32px`), `md` (`36px`); supports `:loading="true"` spinner + automatic `disabled` guard against double-submits.
2. **`AdmInput` & `AdmTextarea` & `AdmSelect`**: Explicit `<label :for>`, helper/character-counter slot, inline validation error slot linked via `aria-describedby` & `aria-invalid`.
3. **`AdmBadge`**: Sharp pill indicators (`Published`, `Draft`, `Unpublished changes`, `Archived`).
4. **`AdmTable`**: Full-width keyboard-accessible table with search bar slot, category/status filters, clean empty state CTA, skeleton rows on load, and accessible Up/Down reorder buttons alongside optional drag handle.
5. **`AdmDialog` & `AdmSheet`**: Built on `reka-ui` Dialog (`Escape` close, backdrop click close, focus trap, scroll lock, focus restoration on close).
6. **`AdmSwitch`**: Explicit `role="switch"`, `aria-checked`, accessible label pairing for visibility/publish toggles.
7. **`AdmToastRegion`**: Bottom-right stacked `aria-live="polite"` status region with dismiss button.
8. **`AdmEditorShell`**: Consistent Notion-style two-zone layout for long editors (Hero/Personal & Case Studies): main block writing canvas on the left (~`68ch` optimal reading width) + compact sticky inspector rail (`300px`) for status, visibility, slug, tags, SEO, and Publish/Revision actions.
