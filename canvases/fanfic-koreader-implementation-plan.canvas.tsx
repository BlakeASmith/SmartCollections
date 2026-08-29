// cursor-canvas-title: Fanfic-Organizer → KOReader Implementation Plan

import {
  Callout,
  Card,
  CardBody,
  CardHeader,
  Code,
  CollapsibleSection,
  Divider,
  Grid,
  H1,
  H2,
  H3,
  Pill,
  Row,
  Stack,
  Stat,
  Table,
  Text,
  TodoListCard,
  useHostTheme,
} from "cursor/canvas";

const phases = [
  {
    id: "p1",
    content: "Phase 1 — Minimal KOReader plugin (fanficcollections.koplugin)",
    status: "pending" as const,
  },
  {
    id: "p1a",
    content: "metadata.lua: load fanfic.collections.json, resolve lpath → file path",
    status: "pending" as const,
  },
  {
    id: "p1b",
    content: "main.lua: collection picker menu + BookList + tap-to-read",
    status: "pending" as const,
  },
  {
    id: "p1c",
    content: "Optional startup sync: mirror #collections into KOReader shelves",
    status: "pending" as const,
  },
  {
    id: "p2",
    content: "Phase 2 — fanfic-organizer deploy (ao3kit/koreader/)",
    status: "pending" as const,
  },
  {
    id: "p2a",
    content: "build_collections_index(): only lpath + collections (+ title/authors)",
    status: "pending" as const,
  },
  {
    id: "p2b",
    content: "install_plugin(): copy .koplugin to .adds/koreader/plugins/",
    status: "pending" as const,
  },
  {
    id: "p2c",
    content: "deploy_metadata(): write cache/fanfic.collections.json atomically",
    status: "pending" as const,
  },
  {
    id: "p3",
    content: "Phase 3 — Calibre plugin hooks",
    status: "pending" as const,
  },
  {
    id: "p3a",
    content: "USB connect: device_metadata_available → wait for jobs → deploy",
    status: "pending" as const,
  },
  {
    id: "p3b",
    content: "After Recompute collections job completes → redeploy index",
    status: "pending" as const,
  },
  {
    id: "p3c",
    content: "Settings: Enable KOReader support + optional auto-shelf sync",
    status: "pending" as const,
  },
  {
    id: "p4",
    content: "Phase 4 — Release & wife validation",
    status: "pending" as const,
  },
  {
    id: "p4a",
    content: "Bundle addon in FanFicOrganizer zip under resources/koreader/",
    status: "pending" as const,
  },
  {
    id: "p4b",
    content: "One-page setup checklist; test on her Kobo with one collection",
    status: "pending" as const,
  },
];

const repoLayoutRows = [
  ["fanfic-organizer/ao3kit/koreader/deploy.py", "Python", "Build JSON index, copy plugin, atomic write"],
  ["fanfic-organizer/addons/koreader-collections/fanficcollections.koplugin/", "Lua", "Reader-side UI (~150 lines)"],
  ["fanfic-organizer/calibre-plugin/koreader_support.py", "Python", "USB hooks + settings UI"],
  ["fanfic-organizer/makeplugin.py", "Python", "Include addon in release zip"],
];

const koboPathsRows = [
  [".adds/koreader/plugins/fanficcollections.koplugin/", "Installed by fanfic-organizer on USB sync"],
  [".adds/koreader/cache/fanfic.collections.json", "Collections-only index (deployed from Calibre)"],
  [".adds/koreader/settings/collections.lua", "KOReader shelves (only if auto-sync enabled)"],
  ["Book folders (Author/Title.epub)", "Unchanged — Calibre sync as today"],
];

const compareRows = [
  ["Full Smart Collections", "Tag/author/series/custom filters, smart shelves", "Power users, complex search"],
  ["Minimal fanfic plugin (this plan)", "Browse by #collections only", "Wife workflow — sync & read"],
  ["Full metadata.calibre deploy", "Large file, all custom columns", "Only if keeping Smart Collections"],
  ["Collections-only JSON", "Small, fast, purpose-built", "Recommended for this plan"],
];

const jsonExample = `[
  {
    "lpath": "Author Name/Book Title.epub",
    "title": "Book Title",
    "authors": ["Author Name"],
    "collections": ["Harry Potter", "Fluff"]
  }
]`;

function FlowDiagram() {
  const theme = useHostTheme();
  const box = (label: string, sub: string, accent?: boolean) => (
    <div
      style={{
        background: accent ? theme.fill.secondary : theme.bg.elevated,
        border: `1px solid ${theme.stroke.secondary}`,
        borderRadius: 6,
        padding: "10px 14px",
        minWidth: 120,
        flex: "1 1 140px",
      }}
    >
      <Text weight="semibold" size="small">
        {label}
      </Text>
      <Text tone="tertiary" size="small">
        {sub}
      </Text>
    </div>
  );

  const arrow = (
    <Text tone="tertiary" size="small" style={{ padding: "0 4px", alignSelf: "center" }}>
      →
    </Text>
  );

  return (
    <Stack gap={8}>
      <Text tone="secondary" size="small">
        End-to-end data flow (wife workflow)
      </Text>
      <Row gap={6} style={{ flexWrap: "wrap", alignItems: "stretch" }}>
        {box("Calibre + fanfic-organizer", "Recompute collections on PC")}
        {arrow}
        {box("USB sync", "Send books + deploy JSON + plugin", true)}
        {arrow}
        {box("Kobo KOReader", "Read fanfic.collections.json")}
        {arrow}
        {box("Fanfic collections menu", "Picker → BookList → reader")}
      </Row>
      <Text tone="quaternary" size="small">
        Source: architecture plan · Aug 2026
      </Text>
    </Stack>
  );
}

export default function FanficKoreaderImplementationPlan() {
  const theme = useHostTheme();

  return (
    <Stack gap={20} style={{ padding: 24, maxWidth: 960 }}>
      <Stack gap={6}>
        <H1>Fanfic-Organizer → KOReader</H1>
        <Text tone="secondary">
          Minimal add-on: sync collections per book from Calibre to Kobo, auto-install a tiny KOReader plugin,
          browse by fanfic-organizer collection names.
        </Text>
      </Stack>

      <Callout tone="info" title="Primary goal">
        Wife manages collections in Calibre with fanfic-organizer, plugs in Kobo, opens KOReader, picks a
        collection, reads — no manual metadata.calibre copying.
      </Callout>

      <Grid columns={3} gap={12}>
        <Stat label="KOReader Lua (~150 lines)" value="Minimal" />
        <Stat label="JSON: lpath + collections" value="Small" tone="info" />
        <Stat label="Device risk (user storage)" value="Low" tone="success" />
      </Grid>

      <Card>
        <CardHeader trailing={<Pill active>Recommended</Pill>}>Architecture</CardHeader>
        <CardBody>
          <FlowDiagram />
        </CardBody>
      </Card>

      <Card>
        <CardHeader>Implementation phases</CardHeader>
        <CardBody>
          <TodoListCard todos={phases} defaultExpanded />
        </CardBody>
      </Card>

      <Grid columns={2} gap={16}>
        <Card>
          <CardHeader>Repository layout (fanfic-organizer)</CardHeader>
          <CardBody style={{ padding: 0 }}>
            <Table
              headers={["Path", "Lang", "Role"]}
              rows={repoLayoutRows}
              framed={false}
              striped
            />
          </CardBody>
        </Card>

        <Card>
          <CardHeader>Kobo file targets</CardHeader>
          <CardBody style={{ padding: 0 }}>
            <Table headers={["Path on device", "Purpose"]} rows={koboPathsRows} framed={false} striped />
          </CardBody>
        </Card>
      </Grid>

      <CollapsibleSection title="Collections-only JSON format" defaultOpen count={4}>
        <Stack gap={10} style={{ paddingLeft: 8 }}>
          <Text tone="secondary" size="small">
            Deployed to .adds/koreader/cache/fanfic.collections.json — built from device.books() during USB
            sync so lpath matches files on the Kobo.
          </Text>
          <Code>{jsonExample}</Code>
          <Table
            headers={["Field", "Required", "Notes"]}
            rows={[
              ["lpath", "Yes", "Relative path from KOReader home_dir to EPUB"],
              ["collections", "Yes", "String array from fanfic-organizer #collections column"],
              ["title", "No", "Improves BookList display"],
              ["authors", "No", "Improves BookList display"],
            ]}
            framed
            striped
          />
        </Stack>
      </CollapsibleSection>

      <CollapsibleSection title="Calibre deploy logic (Python)" count={3}>
        <Stack gap={10} style={{ paddingLeft: 8 }}>
          <H3>Triggers</H3>
          <Text tone="secondary" size="small">
            1. device_metadata_available after Calibre finishes device jobs · 2. After Recompute collections
            completes · 3. Manual menu item Deploy to KOReader
          </Text>
          <H3>build_collections_index(db, device)</H3>
          <Text tone="secondary" size="small">
            Iterate device.books(main_memory=True) · match db_id · read mi.get("#collections") · emit minimal
            JSON array.
          </Text>
          <H3>Atomic write</H3>
          <Text tone="secondary" size="small">
            Write to fanfic.collections.json.tmp → fsync → os.replace. Same pattern for plugin copytree to
            plugins/fanficcollections.koplugin/.
          </Text>
        </Stack>
      </CollapsibleSection>

      <CollapsibleSection title="KOReader plugin behavior (Lua)" count={4}>
        <Stack gap={10} style={{ paddingLeft: 8 }}>
          <Table
            headers={["UI entry", "Behavior"]}
            rows={[
              ["Search → Fanfic collections", "Menu of collection names with book counts"],
              ["Tap collection", "KOReader BookList (title — author)"],
              ["Tap book", "ReaderUI:showReader(path)"],
              ["Startup (optional)", "Sync #collections → ReadCollection shelves"],
            ]}
            framed
            striped
          />
          <Callout tone="warning" title="Not the same as Smart Collections">
            Does not use custom columns settings, tag filters, or smartcollections.metadata.calibre. Hardcoded
            to fanfic.collections.json and #collections only.
          </Callout>
        </Stack>
      </CollapsibleSection>

      <Divider />

      <H2>Approach comparison</H2>
      <Table
        headers={["Approach", "Scope", "Best for"]}
        rows={compareRows}
        rowTone={[undefined, "success", undefined, "success"]}
        framed
        striped
      />

      <CollapsibleSection title="Safety & recovery" count={4}>
        <Stack gap={8} style={{ paddingLeft: 8 }}>
          <Text tone="secondary" size="small">
            No firmware or .kobo/ system changes. All writes under .adds/koreader/ and existing book folders.
          </Text>
          <Table
            headers={["Problem", "Fix"]}
            rows={[
              ["KOReader crashes on launch", "Delete plugins/fanficcollections.koplugin/ via USB"],
              ["Wrong / empty collections", "Redeploy from Calibre; check fanfic.collections.json"],
              ["Shelves messed up", "Delete settings/collections.lua or disable auto-sync"],
              ["Plugin + metadata fight", "Use one deploy tool; disable Smart Collections sync if both installed"],
            ]}
            framed
            striped
          />
        </Stack>
      </CollapsibleSection>

      <CollapsibleSection title="Relationship to Smart Collections PR" count={2}>
        <Stack gap={8} style={{ paddingLeft: 8 }}>
          <Text tone="secondary" size="small">
            Smart Collections (separate repo) remains useful for complex tag/author/custom-column filters. This
            plan replaces it for the wife use case with a smaller, fanfic-organizer-native addon. PR #1
            Calibre metadata sync is an interim option until fanfic-organizer ships collections-only deploy.
          </Text>
          <Row gap={8}>
            <Pill>Smart Collections: power users</Pill>
            <Pill active>fanfic addon: wife workflow</Pill>
          </Row>
        </Stack>
      </CollapsibleSection>

      <Card variant="borderless">
        <CardHeader>Wife setup (after implementation)</CardHeader>
        <CardBody>
          <Stack gap={6}>
            <Text size="small">
              <Text as="span" weight="semibold">
                One time:
              </Text>{" "}
              Enable KOReader support in fanfic-organizer settings · connect Kobo once to install plugin +
              first sync
            </Text>
            <Text size="small">
              <Text as="span" weight="semibold">
                Every time:
              </Text>{" "}
              Recompute collections in Calibre · USB sync books · KOReader → Fanfic collections → pick shelf →
              read
            </Text>
          </Stack>
        </CardBody>
      </Card>

      <Text tone="quaternary" size="small" style={{ borderTop: `1px solid ${theme.stroke.tertiary}`, paddingTop: 12 }}>
        Plan covers fanfic-organizer repo changes + minimal KOReader plugin · excludes KOReader app install ·
        tested target KOReader 2025.10
      </Text>
    </Stack>
  );
}
