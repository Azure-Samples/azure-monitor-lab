# Scenario guide

Static, read-only companion to the [lab README](../README.md) and [numbered scenarios](../docs/DEMO-SCENARIOS.md). The architecture browser uses the same four lanes and separate Fabric workspace band as the README diagram. Six representative scenarios have shorter guided checklists; all 82 numbered scenarios link to their full walkthroughs in the repository. The source walkthroughs remain authoritative for prerequisites, commands, safety and recovery.

**Explore by lane** gives Azure Health Model its own entry for scenarios 45
(Service Groups and workload health), 46 (SLIs/SLOs), and 81 (user-flow failure
and recovery). The architecture's Azure Health Model card opens this lane.
Architecture cards and the mirroring legend omit preview labels for readability;
this is not a change to service availability or support. The walkthroughs retain
their preview prerequisites and caveats.

The architecture includes every component and connection in the [README SVG](../docs/architecture-overview-sre.svg), plus the existing Control Center entry and the documented App Service/GenAI telemetry and approved-runner connections. It distinguishes the Azure resource group, optional Azure F2 capacity and tenant-scoped Fabric workspace; mirroring is explicitly read-only and no-copy. Desktop connectors recalculate with layout/font changes, route around intervening cards and workspace headings, and highlight on pointer hover or keyboard focus. Flow-log labels identify the deployed VNet Flow Logs rather than legacy NSG flow logs. Smaller layouts omit crossing wires, retain the ordered lanes and Fabric flow, and provide the same textual flow explanation.

Service cards use curated, documented scenario IDs rather than substring searches (for example, OpenTelemetry includes VM scenario 2; ACR does not accidentally match `across`). ACR, Container Apps Job and query packs open clearly labeled setup documentation. Azure Monitor Pipeline appears in Collection & lab operations with just its logo and service name, as a non-interactive visual with no new connections or deployment changes. The [diagram generator](../scripts/gen-architecture-svg.ps1) and editable draw.io overview include the same visual. Typing in search, choosing a lane or using browser Back/Forward clears the service selection; the availability filter still applies to it. Tests check all reference nodes/routes, valid scenario selections, documentation destinations and published assets.

The **Deploy to Azure** section presents the README's three deployment choices as equal rounded tiles: portal (including Network Watcher preparation and required Cloud Shell completion), scripted one-shot, and a staged Bicep/Terraform workshop starting at Stage A. Select a tile to show its commands in the full-width panel below; keyboard users can switch with Left/Right, Home and End. The portal button opens the published `main` wizard. Expand each command panel to copy its PowerShell commands; clipboard access requires HTTPS or localhost and browser permission. A visible message explains how to copy manually if access fails. Commands are never executed by the site.

The blue theme uses the repository's [Azure Observability Lab logo](../docs/azure-observability-lab-logo.svg). Deployment commands are extracted at build time from the README and the [Bicep](../docs/DEPLOY-BICEP-STEP-BY-STEP.md) / [Terraform](../docs/DEPLOY-TERRAFORM-STEP-BY-STEP.md) guides, not maintained as separate snippets. The build fails if the expected sections or command-block counts change; update the extraction and UI instructions alongside those guides.

The hero centers the lab's own telemetry mark with an **Observability Lab** label, rather than a single product logo. The build derives the square mark from the shared lab SVG without changing its artwork or maintaining a second logo source.

The architecture cards and Fabric flow use the repository's [product icons](../docs/icons/), including the Data Collection Rules, Managed Grafana and Azure Monitor Pipeline icons from the official [Azure V25 collection](https://arch-center.azureedge.net/icons/Azure_Public_Service_Icons_V25.zip) and the Eventstream, Eventhouse and Real-Time Dashboard item SVGs from the official [Fabric collection](https://github.com/microsoft/fabric-samples/blob/main/docs-samples/Icons.zip). Their artwork is copied unchanged, with blue containers rather than recoloring, cropping or rotating the marks, following the [Azure](https://learn.microsoft.com/azure/architecture/icons/) and [Fabric](https://learn.microsoft.com/fabric/fundamentals/icons) icon guidance. Fabric item SVGs have no `viewBox`, so they use their native 24x24 canvas size to avoid clipping. Product names remain beside the icons. Managed Prometheus uses the Azure Monitor workspace icon; the customer app groups App Service, SQL, Service Bus and Functions, while custom lab operations use a generic gear symbol. The portal link displays a local, unchanged copy of Microsoft's [official Deploy to Azure badge](https://aka.ms/deploytoazurebutton). Mobile architecture cards place icons above their labels to keep both readable.

The header embeds the shared SVG so its two-line wordmark stays dark against the white header, even when the browser prefers dark mode. “Observability Lab” reads as one line, with Lab accented in blue rather than a detached badge. The same logo is bundled into both web app experiences. The hero illustration has flowing telemetry signals, orbiting satellites, gently drifting labels and pulsing rings. Its pause/resume control freezes the animation without resetting it; reduced-motion preferences disable movement and are respected when changed while the page is open. Without JavaScript the illustration stays static. These signals are decorative, not live Azure telemetry. Other motion remains limited to small hover lifts, arrow/icon movement and a brief panel entrance.

The top-right GitHub logo links explicitly to the repository's `main` branch in a new tab. The mark is served from GitHub's official asset host; the link remains keyboard-accessible and labeled even if the image is unavailable.

**Costs & cleanup**, immediately after deployment, explains the bill's main drivers, links to the pricing calculator and actual Cost Analysis, and distinguishes stopping from deleting resources. The historical estimate and price-reference date come from the README and [cost guide](../docs/COST-GUIDE.md); they are not current quotes. One always-visible copy box shows the two teardown commands from the [README lifecycle section](../README.md#cost-and-lifecycle), with no expansion step. The warning explains that `-Force` skips confirmation; users must check their subscription and resource group before running. Teardown prints asynchronous deletion-verification commands. Copying never executes commands. Shared Network Watcher deletion and permanent purge are not enabled by this example.

## Run locally

From the repository root:

```powershell
npm test --prefix site
python -m http.server 8000 --directory _site
```

Open `http://localhost:8000/`. Node.js 22+ is required for the build. No package install is needed. The build reads `docs/DEMO-SCENARIOS.md` and copies the architecture assets into the ignored `_site/` output folder. It fails if the source scenario numbering/index changes unexpectedly. Use a local HTTP server rather than opening `index.html` directly, since the catalog is fetched as JSON.

The site stores **only checklist step IDs** in the visitor's browser storage. Checkmarks do not deploy, monitor or validate Azure resources and are not evidence of completion. Search, architecture filters and guide selection work without Azure credentials.

Deep links support every documented scenario, including `?scenario=0`, on refresh and browser Back/Forward. Keyboard selection keeps focus on the selected scenario button.

## Publishing

[Scenario Guide Pages](../.github/workflows/scenario-guide-pages.yml) validates pull requests and publishes `_site/` on pushes to `main`. Enable GitHub Pages with **Source: GitHub Actions** in repository settings (if not already enabled). The production URL will be `https://azure-samples.github.io/azure-monitor-lab/`. Branch previews are local; pushing this feature branch does not publish to the production site.

Pages artifacts include the workflow attempt number, and deployment requests that exact name, so rerunning a failed job cannot select duplicate artifacts from earlier attempts. If GitHub's artifact API has not indexed a new upload yet, retry the run rather than bypassing a failed deployment.

The SHA-pinned Pages artifact uploader also pins its nested artifact action. Retain both levels of pinning when updating it; the repository's action policy rejects unpinned nested actions before the publish job starts.
