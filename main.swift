import AppKit
import Combine
import SQLite3
import SwiftUI

// MARK: - Data Models

struct OpenBotAgent: Identifiable, Equatable {
  let id: String
  let name: String
  let model: String
  let provider: String
  let preview: String
  let updatedAt: String
  let isWorking: Bool
}

struct OpenBotSnapshot: Equatable {
  var isOpenBotRunning: Bool = false
  var agents: [OpenBotAgent] = []
  var discordWorkspace: String? = nil
  var discordEnabled: Bool = false
  var teamServerName: String? = nil
  var mobileSessionsCount: Int = 0
  var lastRefreshed: Date = Date()
}

// MARK: - Store (Read-Only SQLite + Dropdown Animation State)

@MainActor
final class OpenBotStore: ObservableObject {
  @Published var snapshot = OpenBotSnapshot()
  @Published var isRefreshing = false

  // OCQuota-style 2-stage liquid dropdown states
  @Published var menuDropdownShown = false
  @Published var menuContentRevealed = false
  @Published var menuDropdownPinned = false
  @Published var menuAnchorWidth: CGFloat = 96
  @Published var hoveredAgentId: String? = nil
  @Published var isCompact: Bool = UserDefaults.standard.bool(forKey: "openbotbar.isCompact") {
    didSet {
      UserDefaults.standard.set(isCompact, forKey: "openbotbar.isCompact")
    }
  }

  var onSnapshotUpdated: (() -> Void)?
  var onCompactToggled: ((Bool) -> Void)?
  private let supportDir: String

  init() {
    let home = FileManager.default.homeDirectoryForCurrentUser.path
    self.supportDir = "\(home)/Library/Application Support/OpenBot"
    refresh()
  }

  func refresh() {
    isRefreshing = true
    let dir = supportDir
    DispatchQueue.global(qos: .userInitiated).async { [weak self] in
      let snap = Self.loadSnapshot(supportDir: dir)
      DispatchQueue.main.async {
        guard let self else { return }
        self.snapshot = snap
        self.isRefreshing = false
        self.onSnapshotUpdated?()
      }
    }
  }

  private nonisolated static func loadSnapshot(supportDir: String) -> OpenBotSnapshot {
    var snap = OpenBotSnapshot()
    snap.lastRefreshed = Date()
    snap.isOpenBotRunning = NSWorkspace.shared.runningApplications.contains {
      $0.bundleIdentifier?.lowercased().contains("openbot") == true
        || $0.localizedName == "OpenBot"
    }

    // Team server / Mobile sessions
    let teamPath = "\(supportDir)/openbot-team-server-v2.json"
    if let data = FileManager.default.contents(atPath: teamPath),
       let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
       let hosts = json["hosts"] as? [[String: Any]],
       let firstHost = hosts.first
    {
      snap.teamServerName = firstHost["serverName"] as? String
      if let sessions = firstHost["sessions"] as? [Any] {
        snap.mobileSessionsCount = sessions.count
      }
    }

    // Read-only SQLite query
    let dbPath = "\(supportDir)/openbot.db"
    var db: OpaquePointer?
    let flags = SQLITE_OPEN_READONLY | SQLITE_OPEN_NOMUTEX
    guard sqlite3_open_v2(dbPath, &db, flags, nil) == SQLITE_OK, let db else {
      return snap
    }
    defer { sqlite3_close(db) }

    // Active agents check
    var busyAgentIds = Set<String>()
    var qStmt: OpaquePointer?
    let qSql = "SELECT agent_id FROM projection_queue_state WHERE status IN ('running', 'working', 'in_progress');"
    if sqlite3_prepare_v2(db, qSql, -1, &qStmt, nil) == SQLITE_OK {
      while sqlite3_step(qStmt) == SQLITE_ROW {
        if let cStr = sqlite3_column_text(qStmt, 0) {
          busyAgentIds.insert(String(cString: cStr))
        }
      }
    }
    sqlite3_finalize(qStmt)

    // Agents list
    var stmt: OpaquePointer?
    let sql = "SELECT agent_id, model, updated_at, agent_json FROM projection_agents ORDER BY sort_order ASC;"
    if sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK {
      var list: [OpenBotAgent] = []
      while sqlite3_step(stmt) == SQLITE_ROW {
        let agentId = sqlite3_column_text(stmt, 0).map { String(cString: $0) } ?? ""
        let model = sqlite3_column_text(stmt, 1).map { String(cString: $0) } ?? ""
        let updatedAt = sqlite3_column_text(stmt, 2).map { String(cString: $0) } ?? ""
        let jsonStr = sqlite3_column_text(stmt, 3).map { String(cString: $0) } ?? "{}"

        var name = agentId
        var provider = ""
        var preview = ""
        if let data = jsonStr.data(using: .utf8),
           let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        {
          name = (obj["name"] as? String) ?? name
          provider = (obj["provider"] as? String) ?? ""
          preview = (obj["preview"] as? String) ?? (obj["description"] as? String) ?? ""
        }

        let shortModel = model.split(separator: "/").last.map(String.init) ?? model
        list.append(
          OpenBotAgent(
            id: agentId,
            name: name,
            model: shortModel,
            provider: provider,
            preview: preview.trimmingCharacters(in: .whitespacesAndNewlines),
            updatedAt: updatedAt,
            isWorking: busyAgentIds.contains(agentId)
          ))
      }
      snap.agents = list
    }
    sqlite3_finalize(stmt)

    // Discord / messaging connection
    var mStmt: OpaquePointer?
    let mSql = "SELECT platform, workspace_name, enabled FROM projection_messaging_connections LIMIT 1;"
    if sqlite3_prepare_v2(db, mSql, -1, &mStmt, nil) == SQLITE_OK {
      if sqlite3_step(mStmt) == SQLITE_ROW {
        snap.discordWorkspace = sqlite3_column_text(mStmt, 1).map { String(cString: $0) }
        snap.discordEnabled = sqlite3_column_int(mStmt, 2) == 1
      }
    }
    sqlite3_finalize(mStmt)

    return snap
  }
}

// MARK: - Helpers

func formatRelativeTime(_ isoString: String) -> String {
  let formatter = ISO8601DateFormatter()
  formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
  var date = formatter.date(from: isoString)
  if date == nil {
    formatter.formatOptions = [.withInternetDateTime]
    date = formatter.date(from: isoString)
  }
  guard let d = date else { return "" }
  let diff = Int(Date().timeIntervalSince(d))
  if diff < 60 { return "เมื่อกี้" }
  if diff < 3600 { return "\(diff / 60) นาที" }
  if diff < 86400 { return "\(diff / 3600) ชม." }
  return "\(diff / 86400) วัน"
}

func formatClock(_ date: Date) -> String {
  let df = DateFormatter()
  df.dateFormat = "HH:mm:ss"
  return df.string(from: date)
}

func openOpenBotApp() {
  let url = URL(fileURLWithPath: "/Applications/OpenBot.app")
  NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration(), completionHandler: nil)
}

// MARK: - OCQuota Shared Visual Primitives

struct GlassBackground: NSViewRepresentable {
  var material: NSVisualEffectView.Material = .hudWindow
  var blendingMode: NSVisualEffectView.BlendingMode = .behindWindow

  func makeNSView(context: Context) -> NSVisualEffectView {
    let view = NSVisualEffectView()
    view.material = material
    view.blendingMode = blendingMode
    view.state = .active
    view.isEmphasized = true
    return view
  }

  func updateNSView(_ nsView: NSVisualEffectView, context: Context) {
    nsView.material = material
    nsView.blendingMode = blendingMode
    nsView.state = .active
  }
}

struct BouncyButtonStyle: ButtonStyle {
  var pressedScale: CGFloat = 0.95

  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .scaleEffect(configuration.isPressed ? pressedScale : 1.0)
      .opacity(configuration.isPressed ? 0.84 : 1.0)
      .animation(.spring(response: 0.22, dampingFraction: 0.68), value: configuration.isPressed)
  }
}

/// Iconic boring.notch / OCQuota drop silhouette: flat top flush with the menu bar,
/// concave top ears curving smoothly into the menu bar, rounded bottom corners.
struct DropNotchShape: Shape {
  var topEarRadius: CGFloat
  var bottomCornerRadius: CGFloat

  var animatableData: AnimatablePair<CGFloat, CGFloat> {
    get { AnimatablePair(topEarRadius, bottomCornerRadius) }
    set {
      topEarRadius = newValue.first
      bottomCornerRadius = newValue.second
    }
  }

  func path(in rect: CGRect) -> Path {
    let ear = max(0, min(topEarRadius, rect.width / 6, rect.height / 2))
    let bot = max(0, min(bottomCornerRadius, (rect.width - ear * 2) / 2, max(0, rect.height - ear)))
    var p = Path()

    p.move(to: CGPoint(x: rect.minX, y: rect.minY))
    p.addQuadCurve(
      to: CGPoint(x: rect.minX + ear, y: rect.minY + ear),
      control: CGPoint(x: rect.minX + ear, y: rect.minY)
    )
    p.addLine(to: CGPoint(x: rect.minX + ear, y: rect.maxY - bot))
    p.addQuadCurve(
      to: CGPoint(x: rect.minX + ear + bot, y: rect.maxY),
      control: CGPoint(x: rect.minX + ear, y: rect.maxY)
    )
    p.addLine(to: CGPoint(x: rect.maxX - ear - bot, y: rect.maxY))
    p.addQuadCurve(
      to: CGPoint(x: rect.maxX - ear, y: rect.maxY - bot),
      control: CGPoint(x: rect.maxX - ear, y: rect.maxY)
    )
    p.addLine(to: CGPoint(x: rect.maxX - ear, y: rect.minY + ear))
    p.addQuadCurve(
      to: CGPoint(x: rect.maxX, y: rect.minY),
      control: CGPoint(x: rect.maxX - ear, y: rect.minY)
    )
    p.closeSubpath()
    return p
  }
}

// MARK: - Pulse Dot (Subtle Monochrome Live Pulse)

struct PulsingDot: View {
  var color: Color
  var active: Bool

  var body: some View {
    ZStack {
      if active {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { context in
          let t = context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1.4) / 1.4
          Circle()
            .fill(color.opacity(max(0, 0.45 * (1.0 - t))))
            .frame(width: 6 + 8 * t, height: 6 + 8 * t)
        }
      }
      Circle()
        .fill(color)
        .frame(width: 6, height: 6)
    }
    .frame(width: 10, height: 10)
  }
}

// MARK: - Agent Row Card (Hover Reactive)

struct AgentGlassRow: View {
  let agent: OpenBotAgent
  let index: Int
  let revealed: Bool
  let isHovered: Bool
  let onHoverChanged: (Bool) -> Void
  let onTap: () -> Void

  var body: some View {
    Button(action: onTap) {
      VStack(alignment: .leading, spacing: 4) {
        HStack(spacing: 6) {
          PulsingDot(
            color: agent.isWorking ? Color.white : Color.white.opacity(0.65),
            active: agent.isWorking
          )

          Text(agent.name)
            .font(.system(size: 12.5, weight: .semibold, design: .rounded))
            .foregroundStyle(Color.white.opacity(0.94))
            .lineLimit(1)

          Spacer(minLength: 6)

          Text(agent.model)
            .font(.system(size: 10, weight: .medium, design: .monospaced))
            .foregroundStyle(Color.white.opacity(0.75))
            .padding(.horizontal, 7)
            .padding(.vertical, 2.5)
            .background(
              Capsule()
                .fill(Color.white.opacity(isHovered ? 0.13 : 0.08))
            )
            .overlay(
              Capsule()
                .strokeBorder(Color.white.opacity(isHovered ? 0.22 : 0.11), lineWidth: 0.7)
            )
        }

        HStack(alignment: .firstTextBaseline, spacing: 6) {
          Text(agent.preview.isEmpty ? "พร้อมรับคำสั่ง..." : agent.preview)
            .font(.system(size: 11, design: .rounded))
            .foregroundStyle(Color.white.opacity(0.52))
            .lineLimit(1)
            .truncationMode(.tail)

          Spacer(minLength: 6)

          let rel = formatRelativeTime(agent.updatedAt)
          if !rel.isEmpty {
            Text(rel)
              .font(.system(size: 9.5, weight: .medium, design: .rounded))
              .foregroundStyle(Color.white.opacity(0.38))
              .monospacedDigit()
          }
        }
      }
      .padding(.horizontal, 11)
      .padding(.vertical, 8.5)
      .background(
        RoundedRectangle(cornerRadius: 12, style: .continuous)
          .fill(
            LinearGradient(
              colors: isHovered
                ? [Color.white.opacity(0.10), Color.white.opacity(0.045)]
                : [Color.white.opacity(0.055), Color.white.opacity(0.02)],
              startPoint: .topLeading,
              endPoint: .bottomTrailing
            )
          )
      )
      .overlay(
        RoundedRectangle(cornerRadius: 12, style: .continuous)
          .strokeBorder(
            LinearGradient(
              colors: isHovered
                ? [Color.white.opacity(0.24), Color.white.opacity(0.07)]
                : [Color.white.opacity(0.12), Color.white.opacity(0.035)],
              startPoint: .topLeading,
              endPoint: .bottomTrailing
            ),
            lineWidth: 0.75
          )
      )
    }
    .buttonStyle(BouncyButtonStyle(pressedScale: 0.975))
    .focusEffectDisabled()
    .onHover { hovering in
      onHoverChanged(hovering)
    }
    .opacity(revealed ? 1 : 0)
    .offset(y: revealed ? 0 : 6)
    .animation(
      .spring(response: 0.36, dampingFraction: 0.80).delay(revealed ? Double(index) * 0.035 : 0),
      value: revealed
    )
  }
}

// MARK: - Inner Content View (Exact OCQuota Obsidian Black Glass Theme)

struct OpenBotPopoverContentView: View {
  @ObservedObject var store: OpenBotStore
  var onOpenApp: () -> Void
  var onRestartOpenBot: () -> Void
  var onQuit: () -> Void

  private var snap: OpenBotSnapshot { store.snapshot }
  private let alertCoral = Color(red: 1.0, green: 0.42, blue: 0.42)

  var body: some View {
    let isCompactNow = store.isCompact
    VStack(alignment: .leading, spacing: isCompactNow ? 9 : 10) {
      headerSection
      summaryCard

      if isCompactNow {
        compactAgentsBar
          .transition(.opacity.combined(with: .move(edge: .top)))
      } else {
        agentsSection
          .transition(.opacity.combined(with: .move(edge: .top)))
      }

      Divider()
        .overlay(Color.white.opacity(0.12))
      footerSection
    }
    .padding(isCompactNow ? 12 : 14)
    .frame(width: isCompactNow ? 328 : 360)
  }

  private var compactAgentsBar: some View {
    let working = snap.agents.filter(\.isWorking).count
    return HStack(spacing: 8) {
      HStack(spacing: 5) {
        ForEach(snap.agents.prefix(5)) { agent in
          Circle()
            .fill(agent.isWorking ? Color.white : Color.white.opacity(0.42))
            .frame(width: 5.5, height: 5.5)
        }
        Text(working > 0 ? "ทำงานอยู่ \(working) ตัว" : "สแตนด์บายทุกตัว")
          .font(.system(size: 10.5, weight: .medium, design: .rounded))
          .foregroundStyle(.secondary)
          .lineLimit(1)
      }

      Spacer(minLength: 4)

      Button {
        store.onCompactToggled?(false)
      } label: {
        HStack(spacing: 4) {
          Text("ดู Agents (\(snap.agents.count))")
            .font(.system(size: 10.5, weight: .semibold, design: .rounded))
          Image(systemName: "chevron.down")
            .font(.system(size: 8.5, weight: .bold))
        }
        .foregroundStyle(Color.white.opacity(0.86))
        .padding(.horizontal, 9)
        .padding(.vertical, 3.5)
        .background(glassPillBackground)
      }
      .buttonStyle(BouncyButtonStyle())
      .focusEffectDisabled()
      .help("ขยายดูรายชื่อ Agent ทั้งหมด")
    }
    .padding(.horizontal, 2)
  }

  // MARK: Header

  private var headerSection: some View {
    HStack(alignment: .center, spacing: 7) {
      Text("OpenBot")
        .font(.system(size: 14.5, weight: .bold, design: .rounded))
        .foregroundStyle(Color.white.opacity(0.95))
        .fixedSize()

      statusBadge

      Spacer(minLength: 4)

      if store.menuDropdownPinned {
        Image(systemName: "pin.fill")
          .font(.caption2)
          .foregroundStyle(.orange)
          .transition(.scale.combined(with: .opacity))
          .help("ปักเปิดค้างอยู่ (คลิกแถบเมนูหรือนอกหน้าต่างเพื่อปิด)")
      }

      Text("• \(formatClock(snap.lastRefreshed))")
        .font(.system(size: 10.5, weight: .medium, design: .monospaced))
        .foregroundStyle(Color.white.opacity(0.45))

      Button {
        store.onCompactToggled?(!store.isCompact)
      } label: {
        Image(systemName: store.isCompact ? "arrow.up.left.and.arrow.down.right" : "arrow.down.right.and.arrow.up.left")
          .font(.system(size: 9.5, weight: .semibold))
          .foregroundStyle(Color.white.opacity(0.78))
          .frame(width: 24, height: 24)
          .background(glassCircleBackground)
      }
      .buttonStyle(BouncyButtonStyle())
      .focusEffectDisabled()
      .help(store.isCompact ? "ขยายเป็นโหมดเต็ม" : "ย่อเป็นโหมดกะทัดรัด")

      Button {
        store.refresh()
      } label: {
        Image(systemName: "arrow.clockwise")
          .font(.system(size: 10.5, weight: .semibold))
          .foregroundStyle(Color.white.opacity(0.78))
          .rotationEffect(.degrees(store.isRefreshing ? 360 : 0))
          .animation(
            store.isRefreshing
              ? .linear(duration: 0.7).repeatForever(autoreverses: false)
              : .default,
            value: store.isRefreshing
          )
          .frame(width: 24, height: 24)
          .background(glassCircleBackground)
      }
      .buttonStyle(BouncyButtonStyle())
      .focusEffectDisabled()
      .help("รีเฟรชข้อมูล")

      Button(action: onOpenApp) {
        Image(systemName: "arrow.up.forward.app")
          .font(.system(size: 10.5, weight: .semibold))
          .foregroundStyle(Color.white.opacity(0.78))
          .frame(width: 24, height: 24)
          .background(glassCircleBackground)
      }
      .buttonStyle(BouncyButtonStyle())
      .focusEffectDisabled()
      .help("เปิดแอป OpenBot")
    }
  }

  private var statusBadge: some View {
    let active = snap.isOpenBotRunning
    let color: Color = active ? Color.white.opacity(0.88) : alertCoral
    return HStack(spacing: 4) {
      Circle()
        .fill(color)
        .frame(width: 5, height: 5)
      Text(active ? "ล่าสุด" : "ปิดอยู่")
        .font(.system(size: 10.5, weight: .medium, design: .rounded))
        .foregroundStyle(color)
    }
    .padding(.horizontal, 7)
    .padding(.vertical, 2.5)
    .background(color.opacity(0.14), in: Capsule())
  }

  // MARK: Summary Card (Matches OCQuota Hero Card)

  private var summaryCard: some View {
    let activeCount = snap.agents.filter(\.isWorking).count
    let totalCount = snap.agents.count
    let progressRatio: Double = totalCount > 0 ? max(0.12, Double(max(1, activeCount)) / Double(totalCount)) : 0

    return VStack(alignment: .leading, spacing: 7) {
      HStack(alignment: .firstTextBaseline) {
        Text(snap.teamServerName ?? "OpenBot Workspace")
          .font(.caption.weight(.semibold))
          .foregroundStyle(Color.white.opacity(0.88))
          .lineLimit(1)
          .truncationMode(.tail)
        Spacer(minLength: 6)
        Text(activeCount > 0 ? "กำลังทำงาน \(activeCount) ตัว" : "สแตนด์บาย")
          .font(.caption2)
          .foregroundStyle(.secondary)
      }

      HStack(alignment: .firstTextBaseline, spacing: 5) {
        Text("\(totalCount)")
          .font(.system(size: 23, weight: .bold, design: .rounded))
          .foregroundStyle(Color.white.opacity(0.95))
          .monospacedDigit()
        Text("Agents พร้อมงาน")
          .font(.caption2)
          .foregroundStyle(.secondary)
        Spacer()
        if let ws = snap.discordWorkspace {
          HStack(spacing: 4) {
            Circle()
              .fill(snap.discordEnabled ? Color.white.opacity(0.88) : Color.white.opacity(0.35))
              .frame(width: 5, height: 5)
            Text(ws)
              .font(.system(size: 12, weight: .semibold, design: .rounded))
              .foregroundStyle(Color.white.opacity(0.92))
          }
        }
      }

      // Monochrome Glass Progress Track
      GeometryReader { geo in
        ZStack(alignment: .leading) {
          Capsule()
            .fill(Color.white.opacity(0.11))
          Capsule()
            .fill(
              LinearGradient(
                colors: [Color.white.opacity(0.70), Color.white.opacity(0.94)],
                startPoint: .leading,
                endPoint: .trailing
              )
            )
            .frame(width: max(8, geo.size.width * (snap.isOpenBotRunning ? progressRatio : 0.04)))
            .animation(.spring(response: 0.48, dampingFraction: 0.78), value: activeCount)
        }
      }
      .frame(height: 5.5)

      HStack(spacing: 8) {
        Label(
          snap.discordEnabled ? "Discord เชื่อมแล้ว" : "Discord ปิดอยู่",
          systemImage: "bubble.left.and.bubble.right"
        )
        .font(.caption2)
        .foregroundStyle(.secondary)

        Spacer()

        Label(
          snap.mobileSessionsCount > 0
            ? "มือถือ \(snap.mobileSessionsCount) เครื่อง"
            : "มือถือ: รอสแกน",
          systemImage: "iphone"
        )
        .font(.caption2.weight(.medium))
        .foregroundStyle(Color.white.opacity(0.75))
      }
    }
    .padding(12)
    .background(glassSurfaceBackground(cornerRadius: 14))
  }

  // MARK: Agents List

  private var agentsSection: some View {
    VStack(spacing: 6.5) {
      ForEach(Array(snap.agents.enumerated()), id: \.element.id) { idx, agent in
        AgentGlassRow(
          agent: agent,
          index: idx,
          revealed: store.menuContentRevealed,
          isHovered: store.hoveredAgentId == agent.id,
          onHoverChanged: { hovering in
            withAnimation(.easeOut(duration: 0.16)) {
              if hovering {
                store.hoveredAgentId = agent.id
              } else if store.hoveredAgentId == agent.id {
                store.hoveredAgentId = nil
              }
            }
          },
          onTap: onOpenApp
        )
      }
    }
  }

  // MARK: Footer (Exact OCQuota Pill Buttons)

  private var footerSection: some View {
    HStack(spacing: 6) {
      Button {
        store.refresh()
      } label: {
        HStack(spacing: 4) {
          Image(systemName: "arrow.clockwise")
            .font(.system(size: 10, weight: .semibold))
          Text("Refresh")
            .font(.system(size: 11, weight: .medium, design: .rounded))
        }
        .foregroundStyle(Color.white.opacity(0.90))
        .fixedSize()
        .padding(.horizontal, 9)
        .padding(.vertical, 5)
        .background(glassPillBackground)
      }
      .buttonStyle(BouncyButtonStyle())
      .focusEffectDisabled()

      Button(action: onOpenApp) {
        HStack(spacing: 4) {
          Image(systemName: "macwindow")
            .font(.system(size: 10, weight: .semibold))
          Text("เปิด OpenBot")
            .font(.system(size: 11, weight: .medium, design: .rounded))
        }
        .foregroundStyle(Color.white.opacity(0.90))
        .fixedSize()
        .padding(.horizontal, 9)
        .padding(.vertical, 5)
        .background(glassPillBackground)
      }
      .buttonStyle(BouncyButtonStyle())
      .focusEffectDisabled()

      Spacer(minLength: 4)

      Button("Restart") {
        onRestartOpenBot()
      }
      .buttonStyle(BouncyButtonStyle())
      .focusEffectDisabled()
      .font(.system(size: 11, weight: .medium, design: .rounded))
      .foregroundStyle(.secondary)
      .fixedSize()

      Button("Quit") {
        onQuit()
      }
      .buttonStyle(BouncyButtonStyle())
      .focusEffectDisabled()
      .font(.system(size: 11, weight: .medium, design: .rounded))
      .foregroundStyle(.secondary)
      .fixedSize()
    }
  }

  // MARK: Glass Surfaces (Exact OCQuota BlackGlass Tokens)

  private var glassPillBackground: some View {
    Capsule()
      .fill(
        LinearGradient(
          colors: [Color.white.opacity(0.09), Color.white.opacity(0.04)],
          startPoint: .top,
          endPoint: .bottom
        )
      )
      .overlay(
        Capsule()
          .strokeBorder(Color.white.opacity(0.12), lineWidth: 0.75)
      )
  }

  private var glassCircleBackground: some View {
    Circle()
      .fill(
        LinearGradient(
          colors: [Color.white.opacity(0.09), Color.white.opacity(0.04)],
          startPoint: .top,
          endPoint: .bottom
        )
      )
      .overlay(
        Circle()
          .strokeBorder(Color.white.opacity(0.13), lineWidth: 0.75)
      )
  }

  private func glassSurfaceBackground(cornerRadius: CGFloat = 14) -> some View {
    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
      .fill(
        LinearGradient(
          colors: [Color.white.opacity(0.06), Color.white.opacity(0.025)],
          startPoint: .topLeading,
          endPoint: .bottomTrailing
        )
      )
      .overlay(
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
          .strokeBorder(
            LinearGradient(
              colors: [Color.white.opacity(0.13), Color.white.opacity(0.04)],
              startPoint: .topLeading,
              endPoint: .bottomTrailing
            ),
            lineWidth: 0.75
          )
      )
  }
}

// MARK: - DropNotch Liquid Wrapper (Exact OCQuota Animation Architecture)

struct OpenBotDropdownWrapperView: View {
  @ObservedObject var store: OpenBotStore
  var expandedHeight: CGFloat
  var compactHeight: CGFloat
  var onOpenApp: () -> Void
  var onRestartOpenBot: () -> Void
  var onQuit: () -> Void

  private var shown: Bool { store.menuDropdownShown }
  private var revealed: Bool { store.menuContentRevealed }

  var body: some View {
    let isCompactNow = store.isCompact
    let earOpen: CGFloat = 14
    let earClosed: CGFloat = 7
    let botOpen: CGFloat = 22
    let botClosed: CGFloat = 10

    let openContentWidth: CGFloat = isCompactNow ? 328 : 360
    let openShellWidth: CGFloat = openContentWidth + earOpen * 2
    let closedShellWidth: CGFloat = max(116, store.menuAnchorWidth)
    let targetHeight: CGFloat = isCompactNow ? compactHeight : expandedHeight

    let shellWidth: CGFloat = shown ? openShellWidth : closedShellWidth
    let shellHeight: CGFloat = shown ? targetHeight : 10
    let currentEar: CGFloat = shown ? earOpen : earClosed
    let currentBot: CGFloat = shown ? botOpen : botClosed

    VStack(spacing: 0) {
      ZStack(alignment: .top) {
        // 1. Frosted Glass base
        GlassBackground(material: .hudWindow)

        // 2. Monochrome Obsidian Black Glass fill (exact OCQuota BlackGlass)
        LinearGradient(
          colors: [
            Color.black.opacity(0.92),
            Color(red: 0.02, green: 0.02, blue: 0.025).opacity(0.95),
          ],
          startPoint: .top,
          endPoint: .bottom
        )
        .allowsHitTesting(false)

        // Subtle top glass rim reflection
        LinearGradient(
          colors: [
            Color.white.opacity(0.07),
            Color.clear,
          ],
          startPoint: .top,
          endPoint: UnitPoint(x: 0.5, y: 0.18)
        )
        .allowsHitTesting(false)

        // 3. Inner UI Content (fades, unblurs, scales & glides in as shell unfolds)
        OpenBotPopoverContentView(
          store: store,
          onOpenApp: onOpenApp,
          onRestartOpenBot: onRestartOpenBot,
          onQuit: onQuit
        )
        .frame(width: openContentWidth)
        .padding(.horizontal, earOpen)
        .opacity(revealed ? 1.0 : 0.0)
        .blur(radius: revealed ? 0.0 : 6.0)
        .scaleEffect(revealed ? 1.0 : 0.94, anchor: .top)
        .offset(y: revealed ? 0 : -10)
        .allowsHitTesting(revealed)
      }
      .frame(width: shellWidth, height: shellHeight, alignment: .top)
      .clipShape(DropNotchShape(topEarRadius: currentEar, bottomCornerRadius: currentBot))
      .overlay(
        DropNotchShape(topEarRadius: currentEar, bottomCornerRadius: currentBot)
          .stroke(
            LinearGradient(
              colors: [
                Color.clear,
                Color.white.opacity(shown ? 0.16 : 0.04),
                Color.white.opacity(shown ? 0.08 : 0.02),
              ],
              startPoint: .top,
              endPoint: .bottom
            ),
            lineWidth: 0.85
          )
      )
      .opacity(shown ? 1.0 : 0.0)
      .shadow(
        color: Color.black.opacity(shown ? 0.65 : 0.0),
        radius: shown ? 20 : 2,
        x: 0,
        y: shown ? 10 : 0
      )
      .animation(.spring(response: 0.44, dampingFraction: 0.74), value: shown)
      .animation(.spring(response: 0.36, dampingFraction: 0.78), value: revealed)
      .animation(.spring(response: 0.34, dampingFraction: 0.76), value: store.isCompact)
      .preferredColorScheme(.dark)

      Spacer(minLength: 0)
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
  }
}

// MARK: - AppKit Window & Hover Tracking (Exact OCQuota Pattern)

final class KeyablePanel: NSPanel {
  override var canBecomeKey: Bool { true }
  override var canBecomeMain: Bool { false }
}

final class StatusBarHoverView: NSView {
  var onHoverChanged: ((Bool) -> Void)?
  private var trackingArea: NSTrackingArea?

  override func hitTest(_ point: NSPoint) -> NSView? {
    return nil
  }

  override func updateTrackingAreas() {
    super.updateTrackingAreas()
    if let existing = trackingArea {
      removeTrackingArea(existing)
    }
    let area = NSTrackingArea(
      rect: bounds,
      options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
      owner: self,
      userInfo: nil
    )
    addTrackingArea(area)
    trackingArea = area
  }

  override func mouseEntered(with event: NSEvent) {
    super.mouseEntered(with: event)
    onHoverChanged?(true)
  }

  override func mouseExited(with event: NSEvent) {
    super.mouseExited(with: event)
    onHoverChanged?(false)
  }
}

final class HoverTrackingContainerView: NSView {
  var onHoverChanged: ((Bool) -> Void)?
  private var trackingArea: NSTrackingArea?

  override func updateTrackingAreas() {
    super.updateTrackingAreas()
    if let existing = trackingArea {
      removeTrackingArea(existing)
    }
    let area = NSTrackingArea(
      rect: bounds,
      options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
      owner: self,
      userInfo: nil
    )
    addTrackingArea(area)
    trackingArea = area
  }

  override func mouseEntered(with event: NSEvent) {
    super.mouseEntered(with: event)
    onHoverChanged?(true)
  }

  override func mouseExited(with event: NSEvent) {
    super.mouseExited(with: event)
    onHoverChanged?(false)
  }
}

// MARK: - App Delegate

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
  private let store = OpenBotStore()
  private var statusItem: NSStatusItem!
  private var dropdownPanel: KeyablePanel?
  private var hostingController: NSHostingController<OpenBotDropdownWrapperView>?

  private var hoverOverButton = false
  private var hoverOverPanel = false
  private var closeWorkItem: DispatchWorkItem?
  private var openAnimWorkItem: DispatchWorkItem?
  private var contentRevealWorkItem: DispatchWorkItem?
  private var hidePanelWorkItem: DispatchWorkItem?
  private var refreshTimer: Timer?
  private var globalClickMonitor: Any?
  private var localKeyMonitor: Any?

  // Extra width/height padding so DropNotch drop shadow never clips
  private let panelWidth: CGFloat = 434
  private var resizeWorkItem: DispatchWorkItem?

  private var expandedContentHeight: CGFloat {
    let count = max(1, store.snapshot.agents.count)
    // Header(28) + Summary(112) + Agents(count * 57) + Divider(12) + Footer(30) + Padding(56)
    return min(580, CGFloat(228 + count * 57))
  }

  private let compactContentHeight: CGFloat = 248

  private var currentPanelHeight: CGFloat {
    (store.isCompact ? compactContentHeight : expandedContentHeight) + 36
  }

  func applicationDidFinishLaunching(_ notification: Notification) {
    NSApp.setActivationPolicy(.accessory)

    statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    configureStatusItem()

    store.onSnapshotUpdated = { [weak self] in
      self?.updateStatusButtonDisplay()
      if let self, let panel = self.dropdownPanel, panel.isVisible {
        self.updateWrapperHeight()
        self.positionDropdown(panel)
      }
    }

    store.onCompactToggled = { [weak self] newCompact in
      self?.setCompactMode(newCompact)
    }

    refreshTimer = Timer.scheduledTimer(withTimeInterval: 8.0, repeats: true) { [weak self] _ in
      Task { @MainActor [weak self] in
        self?.store.refresh()
      }
    }

    DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
      self.updateStatusButtonDisplay()
    }
  }

  private func configureStatusItem() {
    guard let button = statusItem.button else { return }
    button.imagePosition = .imageLeading
    button.font = NSFont.monospacedDigitSystemFont(ofSize: NSFont.systemFontSize, weight: .medium)
    button.target = self
    button.action = #selector(statusButtonClicked)
    button.sendAction(on: [.leftMouseUp, .rightMouseUp])

    updateStatusButtonDisplay()

    let hoverOverlay = StatusBarHoverView(frame: button.bounds)
    hoverOverlay.autoresizingMask = [.width, .height]
    hoverOverlay.onHoverChanged = { [weak self] hovering in
      Task { @MainActor [weak self] in
        self?.handleButtonHover(hovering)
      }
    }
    button.addSubview(hoverOverlay)
  }

  private func updateStatusButtonDisplay() {
    guard let button = statusItem.button else { return }
    if let img = NSImage(systemSymbolName: "eyes", accessibilityDescription: "OpenBot") {
      img.isTemplate = true
      button.image = img
    }
    let count = store.snapshot.agents.count
    button.title = store.snapshot.isOpenBotRunning ? " OB \(count)" : " OB"
  }

  @objc private func statusButtonClicked() {
    if store.menuDropdownPinned && store.menuDropdownShown {
      store.menuDropdownPinned = false
      collapseDropdown()
    } else {
      store.menuDropdownPinned = true
      expandDropdown(activatePanel: true)
    }
  }

  private func handleButtonHover(_ hovering: Bool) {
    hoverOverButton = hovering
    if hovering {
      closeWorkItem?.cancel()
      expandDropdown(activatePanel: false)
    } else {
      scheduleHoverCollapseIfNeeded()
    }
  }

  private func handlePanelHover(_ hovering: Bool) {
    hoverOverPanel = hovering
    if hovering {
      closeWorkItem?.cancel()
    } else {
      scheduleHoverCollapseIfNeeded()
    }
  }

  private func scheduleHoverCollapseIfNeeded() {
    closeWorkItem?.cancel()
    guard !store.menuDropdownPinned else { return }
    let work = DispatchWorkItem { [weak self] in
      guard let self else { return }
      guard !self.store.menuDropdownPinned, !self.hoverOverButton, !self.hoverOverPanel else { return }
      self.collapseDropdown()
    }
    closeWorkItem = work
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.24, execute: work)
  }

  private func setCompactMode(_ compact: Bool) {
    resizeWorkItem?.cancel()
    if !compact {
      // Expanding: enlarge panel container first so spring unfurl never clips
      if let panel = dropdownPanel {
        positionDropdown(panel, heightOverride: expandedContentHeight + 36)
      }
      withAnimation(.spring(response: 0.34, dampingFraction: 0.76)) {
        store.isCompact = false
      }
    } else {
      // Collapsing: spring UI smaller first, then shrink panel frame after animation settles
      withAnimation(.spring(response: 0.34, dampingFraction: 0.76)) {
        store.isCompact = true
      }
      let work = DispatchWorkItem { [weak self] in
        guard let self, self.store.isCompact, let panel = self.dropdownPanel, panel.isVisible else { return }
        self.positionDropdown(panel, heightOverride: self.compactContentHeight + 36)
      }
      resizeWorkItem = work
      DispatchQueue.main.asyncAfter(deadline: .now() + 0.36, execute: work)
    }
  }

  private func makeWrapperView() -> OpenBotDropdownWrapperView {
    OpenBotDropdownWrapperView(
      store: store,
      expandedHeight: expandedContentHeight,
      compactHeight: compactContentHeight,
      onOpenApp: { [weak self] in
        openOpenBotApp()
        self?.store.menuDropdownPinned = false
        self?.collapseDropdown()
      },
      onRestartOpenBot: { [weak self] in
        self?.restartOpenBot()
        self?.store.menuDropdownPinned = false
        self?.collapseDropdown()
      },
      onQuit: { NSApplication.shared.terminate(nil) }
    )
  }

  private func updateWrapperHeight() {
    hostingController?.rootView = makeWrapperView()
  }

  private func ensurePanel() -> KeyablePanel {
    if let existing = dropdownPanel {
      updateWrapperHeight()
      return existing
    }

    let hosting = NSHostingController(rootView: makeWrapperView())
    hosting.view.wantsLayer = true
    hosting.view.layer?.backgroundColor = NSColor.clear.cgColor
    hosting.view.autoresizingMask = [.width, .height]
    self.hostingController = hosting

    let container = HoverTrackingContainerView(
      frame: NSRect(x: 0, y: 0, width: panelWidth, height: currentPanelHeight)
    )
    container.wantsLayer = true
    container.layer?.backgroundColor = NSColor.clear.cgColor
    hosting.view.frame = container.bounds
    container.addSubview(hosting.view)
    container.onHoverChanged = { [weak self] hovering in
      Task { @MainActor [weak self] in
        self?.handlePanelHover(hovering)
      }
    }

    let panel = KeyablePanel(
      contentRect: NSRect(x: 0, y: 0, width: panelWidth, height: currentPanelHeight),
      styleMask: [.borderless, .nonactivatingPanel],
      backing: .buffered,
      defer: false
    )
    panel.isOpaque = false
    panel.backgroundColor = .clear
    panel.hasShadow = false
    panel.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.mainMenuWindow)) + 2)
    panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
    panel.hidesOnDeactivate = false
    panel.acceptsMouseMovedEvents = true
    panel.ignoresMouseEvents = false
    panel.contentView = container

    self.dropdownPanel = panel
    return panel
  }

  private func positionDropdown(_ panel: KeyablePanel, heightOverride: CGFloat? = nil) {
    let screen = statusItem.button?.window?.screen ?? NSScreen.main ?? NSScreen.screens.first
    let visible = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)

    let buttonFrame = statusItem.button?.window?.frame
      ?? NSRect(x: visible.maxX - 240, y: visible.maxY, width: 72, height: 24)

    let height = heightOverride ?? currentPanelHeight
    let rawX = buttonFrame.midX - panelWidth / 2
    let clampedX = max(visible.minX + 4, min(rawX, visible.maxX - panelWidth - 4))
    // Flush right against the bottom edge of the macOS menu bar so DropNotch emerges directly out of it
    let topY = min(buttonFrame.minY + 1, visible.maxY + 1)
    let originY = topY - height

    store.menuAnchorWidth = max(96, buttonFrame.width + 20)
    panel.setFrame(
      NSRect(x: round(clampedX), y: round(originY), width: panelWidth, height: height),
      display: true,
      animate: false
    )
  }

  private func expandDropdown(activatePanel: Bool) {
    closeWorkItem?.cancel()
    hidePanelWorkItem?.cancel()
    openAnimWorkItem?.cancel()
    contentRevealWorkItem?.cancel()

    store.refresh()

    let panel = ensurePanel()
    let wasAlreadyShown = store.menuDropdownShown && panel.isVisible

    positionDropdown(panel)
    installOutsideClickMonitor()

    if wasAlreadyShown {
      if activatePanel { panel.makeKey() }
      return
    }

    // Start collapsed before spring unfurl
    store.menuDropdownShown = false
    store.menuContentRevealed = false
    panel.orderFront(nil)
    if activatePanel {
      panel.makeKey()
    }
    panel.contentView?.layoutSubtreeIfNeeded()

    // Stage 1 (+16ms): Liquid spring unfurl of the Obsidian Black Glass DropNotch
    let openWork = DispatchWorkItem { [weak self] in
      guard let self else { return }
      withAnimation(.spring(response: 0.44, dampingFraction: 0.74, blendDuration: 0.1)) {
        self.store.menuDropdownShown = true
      }
    }
    openAnimWorkItem = openWork
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.016, execute: openWork)

    // Stage 2 (+85ms): Crisp unblur + glide-in of inner content
    let revealWork = DispatchWorkItem { [weak self] in
      guard let self, self.store.menuDropdownShown else { return }
      withAnimation(.spring(response: 0.36, dampingFraction: 0.80)) {
        self.store.menuContentRevealed = true
      }
    }
    contentRevealWorkItem = revealWork
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.085, execute: revealWork)
  }

  private func collapseDropdown() {
    closeWorkItem?.cancel()
    openAnimWorkItem?.cancel()
    contentRevealWorkItem?.cancel()
    hidePanelWorkItem?.cancel()
    removeOutsideClickMonitor()

    // Stage 1: Blur/fade content while DropNotch smoothly retracts into the menu bar
    withAnimation(.easeIn(duration: 0.14)) {
      store.menuContentRevealed = false
    }
    withAnimation(.spring(response: 0.32, dampingFraction: 0.84)) {
      store.menuDropdownShown = false
    }

    let hideWork = DispatchWorkItem { [weak self] in
      guard let self, !self.store.menuDropdownShown else { return }
      self.dropdownPanel?.orderOut(nil)
    }
    hidePanelWorkItem = hideWork
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.34, execute: hideWork)
  }

  private func installOutsideClickMonitor() {
    if globalClickMonitor == nil {
      globalClickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
        Task { @MainActor [weak self] in
          guard let self, self.store.menuDropdownShown else { return }
          self.store.menuDropdownPinned = false
          self.collapseDropdown()
        }
      }
    }
    if localKeyMonitor == nil {
      localKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown]) { [weak self] event in
        if event.keyCode == 53 {
          Task { @MainActor [weak self] in
            self?.store.menuDropdownPinned = false
            self?.collapseDropdown()
          }
          return nil
        }
        return event
      }
    }
  }

  private func removeOutsideClickMonitor() {
    if let monitor = globalClickMonitor {
      NSEvent.removeMonitor(monitor)
      globalClickMonitor = nil
    }
    if let monitor = localKeyMonitor {
      NSEvent.removeMonitor(monitor)
      localKeyMonitor = nil
    }
  }

  private func restartOpenBot() {
    for app in NSWorkspace.shared.runningApplications where app.localizedName == "OpenBot" {
      app.terminate()
    }
    DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
      openOpenBotApp()
    }
  }
}

// MARK: - Main Entry Point

MainActor.assumeIsolated {
  let app = NSApplication.shared
  let delegate = AppDelegate()
  app.delegate = delegate
  app.run()
}
