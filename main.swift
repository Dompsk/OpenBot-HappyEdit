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

enum MainTab: String, CaseIterable, Identifiable {
  case agents = "Agents"
  case guide = "คู่มือใช้งาน"
  var id: String { rawValue }
}

enum GuideSection: String, CaseIterable, Identifiable {
  case team = "ทีม 25 ตัว"
  case playbooks = "Playbooks"
  case prompts = "Prompt"
  case setup = "ตั้งค่า & กฎ"
  var id: String { rawValue }
}

// MARK: - Built-in Guide Data

struct GuideAgentItem: Identifiable {
  let id: String
  let name: String
  let model: String
  let role: String
  init(_ name: String, _ model: String, _ role: String) {
    self.id = name
    self.name = name
    self.model = model
    self.role = role
  }
}

struct GuideTeamGroup: Identifiable {
  let id: String
  let title: String
  let badge: String
  let dotColor: Color
  let members: [GuideAgentItem]
}

struct GuidePlaybook: Identifiable {
  let id: String
  let title: String
  let steps: [String]
  let detail: String
}

struct GuidePromptTemplate: Identifiable {
  let id: String
  let title: String
  let target: String
  let prompt: String
}

enum OpenBotGuideData {
  static let teamGroups: [GuideTeamGroup] = [
    GuideTeamGroup(
      id: "cmd",
      title: "0. ศูนย์บัญชาการ",
      badge: "สีม่วง",
      dotColor: Color(red: 0.72, green: 0.52, blue: 1.0),
      members: [
        GuideAgentItem("Discord Orchestrator", "beam-free", "รับคำสั่งจาก Discord (HappyLand) / มือถือ และกระจายงานให้ทีม")
      ]
    ),
    GuideTeamGroup(
      id: "research",
      title: "1. วิเคราะห์ วิจัย & ข่าวสาร",
      badge: "สีน้ำเงิน",
      dotColor: Color(red: 0.38, green: 0.68, blue: 1.0),
      members: [
        GuideAgentItem("OC-DeepHight", "deepseek-v4.1-flash (High)", "คิดหลายชั้น ออกแบบระบบ ไล่แก้บั๊กซับซ้อน โจทย์ตรรกะ"),
        GuideAgentItem("OC-NemoUltra", "nemotron-3-ultra-550b", "โมเดล 550B วิจัยเจาะลึก สังเคราะห์เอกสารยาว เปรียบเทียบกลยุทธ์"),
        GuideAgentItem("OC-Tidepool", "tidepool-alpha", "สำรวจเทรนด์ ค้นเว็บ เช็กคู่แข่ง/เครื่องมือใหม่"),
        GuideAgentItem("OC-Particle1", "particle-1", "ย่อยข่าวหลายแหล่ง ทำ Daily Digest อ่านจบใน 1 นาที"),
      ]
    ),
    GuideTeamGroup(
      id: "dev",
      title: "2. โค้ด ตรวจทาน & เครื่องมือ",
      badge: "สีเขียว",
      dotColor: Color(red: 0.34, green: 0.86, blue: 0.58),
      members: [
        GuideAgentItem("OC-BigPickle", "big-pickle", "วิศวกรหลัก เขียน/แก้โค้ด สร้าง Automation จัดการไฟล์/DB"),
        GuideAgentItem("OC-MimoFlash", "mimo-v2.6-flash", "โค้ดสั้น สคริปต์ไว Prototype เร็วๆ Regex / SQL"),
        GuideAgentItem("OC-Iceman", "iceman-free", "Code Review หาบั๊ก edge cases ความเสี่ยงและช่องโหว่"),
        GuideAgentItem("OC-ScaleDownTool", "scaledown/toolcall", "เรียกใช้ Tools, MCP, API พารามิเตอร์ซับซ้อน"),
        GuideAgentItem("OC-Flint40B", "flint-40b", "จัดโครงสร้าง JSON/CSV/Table เขียนคู่มือ SOP และเช็กลิสต์"),
        GuideAgentItem("OC-MistralLarge", "mistral-large-latest", "โค้ด สคริปต์ Automation และเอกสารโควต้าสูง (Mistral Free)"),
      ]
    ),
    GuideTeamGroup(
      id: "content",
      title: "3. คอนเทนต์ ภาษา & ครีเอทีฟ",
      badge: "สีส้ม",
      dotColor: Color(red: 1.0, green: 0.68, blue: 0.32),
      members: [
        GuideAgentItem("Gemi-NeonLow", "gemini-4-neon (AG)", "วางแผนโปรเจกต์ & คอนเทนต์ไทยระดับเผยแพร่ (เก็บไว้กับงานสำคัญ)"),
        GuideAgentItem("OC-Gemma4-31B", "gemma-4-31b-it", "แปลไทย-อังกฤษ ขัดเกลาสำนวน เขียนอีเมล/บทความฟรี"),
        GuideAgentItem("OC-Gemma4-26B", "gemma-4-26b-a4b", "ร่างคำตอบแชต/ลูกค้า สรุปบทความและข่าวสารไว"),
        GuideAgentItem("OC-Ernie55", "ernie-5.5-flash", "แปลจีน-ไทย-อังกฤษ ค้นข้อมูลตลาด/สินค้าฝั่งเอเชีย"),
        GuideAgentItem("OC-Seaglass", "seaglass-alpha", "ระดมสมอง ไอเดียแคมเปญ ตั้งชื่อ ร่างแคปชันหลายมุม"),
        GuideAgentItem("OC-GoogleFlash", "gemini-flash-latest", "อ่านเอกสารยาว 1M+ & คอนเทนต์ไทยฟรี (Google AI Studio)"),
      ]
    ),
    GuideTeamGroup(
      id: "ops",
      title: "4. ภาพ ปฏิบัติการ งานไว & สำรอง",
      badge: "สีฟ้า/เทา",
      dotColor: Color(red: 0.55, green: 0.84, blue: 0.96),
      members: [
        GuideAgentItem("OC-NemoSuperVL", "nemotron-3.5-super-vl", "อ่านภาพ สกรีนช็อต สลิป OCR กราฟ ตาราง ตรวจ UI/UX"),
        GuideAgentItem("OC-NemoNanoOmni", "nemotron-3-nano-omni", "วิเคราะห์สื่อผสมมัลติโมดอล + คิดเหตุผล (สำรอง SuperVL)"),
        GuideAgentItem("OC-BeamMedium", "beam-free", "ผู้ช่วยสารพัดประโยชน์ งานประจำวัน ค้นเว็บ/ใช้คอมฯ"),
        GuideAgentItem("OC-NemoLightning", "nemotron-3.5-lightning", "รันงานด่วนหลายขั้น คัดแยก/จัดรูปแบบข้อมูลจำนวนมาก"),
        GuideAgentItem("OC1-Hy4", "hy4-flash (None)", "ตอบไวสุด สรุปสั้น ค้นข้อมูลเบื้องต้น ตรวจคำผิด (QA)"),
        GuideAgentItem("OC-LFM3-1.7B", "lfm-3-1.7b (None)", "โมเดลจิ๋วไวสุด ติดแท็ก แยกหมวด ดึงคีย์เวิร์ด"),
        GuideAgentItem("OC-AutoFree", "openrouter/free", "ตัวสำรองอัตโนมัติ สลับโมเดลฟรีที่ว่างเมื่อติด Rate Limit"),
        GuideAgentItem("OC-GroqSpeed", "groq/gpt-oss-120b", "สายสปีดสูงสุดบน Groq LPU สำหรับรัน Workflow & ตอบด่วน"),
      ]
    ),
  ]

  static let playbooks: [GuidePlaybook] = [
    GuidePlaybook(
      id: "pb-a",
      title: "Playbook A: พัฒนาโค้ด / ฟีเจอร์ใหม่ให้เป๊ะ",
      steps: ["OC-DeepHight", "OC-BigPickle", "OC-Iceman", "OC-Flint40B"],
      detail: "ออกแบบสเปกลง Shared/Transfers/ → เขียนโค้ดพร้อมทดสอบ → รีวิวหาบั๊ก/ความปลอดภัย → สรุปคู่มือ SOP"
    ),
    GuidePlaybook(
      id: "pb-b",
      title: "Playbook B: วิจัยตลาด / เทียบเครื่องมือเจาะลึก",
      steps: ["OC-Tidepool", "OC-NemoUltra", "OC-Particle1"],
      detail: "กวาดข้อมูลและลิงก์จากเว็บ → สังเคราะห์เปรียบเทียบ 550B → ย่อยสรุปผู้บริหารอ่านจบใน 1 นาที"
    ),
    GuidePlaybook(
      id: "pb-c",
      title: "Playbook C: คอนเทนต์ภาษาไทย (ประหยัดโควต้า)",
      steps: ["OC-Seaglass", "OC-Gemma4-31B", "Gemi-NeonLow", "OC1-Hy4"],
      detail: "ระดม 5 ไอเดีย → ร่างเนื้อหาฟรี → ขัดเกลาภาษาไทยระดับเผยแพร่ → ตรวจคำผิดและ QA ขั้นสุดท้าย"
    ),
    GuidePlaybook(
      id: "pb-d",
      title: "Playbook D: แกะสลิป / ภาพลงฐานข้อมูล",
      steps: ["OC-NemoSuperVL", "OC-Flint40B", "OC-BigPickle"],
      detail: "อ่านภาพ/OCR ถอดข้อมูล → จัดรูป JSON/CSV มาตรฐาน → เขียนสคริปต์นำเข้า SQLite / Sheets"
    ),
  ]

  static let prompts: [GuidePromptTemplate] = [
    GuidePromptTemplate(
      id: "p1",
      title: "1. สั่งผ่าน Discord Orchestrator (จ่ายงานอัตโนมัติ)",
      target: "Discord / HappyLand",
      prompt: "@OpenBot ช่วยทำวิจัยเปรียบเทียบเครื่องมือทำวิดีโอ AI 5 ตัวล่าสุด โดยให้ OC-Tidepool เก็บข้อมูลก่อน แล้วให้ OC-NemoUltra สรุปเป็นตารางเปรียบเทียบราคาและจุดเด่น สุดท้ายสรุปสั้นๆ ส่งกลับมาที่นี่"
    ),
    GuidePromptTemplate(
      id: "p2",
      title: "2. สั่งออกแบบสเปกลง Transfers (ส่งต่อเป็นทอด)",
      target: "ห้อง OC-DeepHight",
      prompt: "ช่วยออกแบบระบบแจ้งเตือนลูกค้าทาง LINE/Discord แบบละเอียด แล้วบันทึกแผนไว้ที่ /Users/dompsk/OpenBot/Shared/Transfers/2026-12-02_notify-spec.md"
    ),
    GuidePromptTemplate(
      id: "p3",
      title: "3. สั่งเขียนโค้ดต่อจากไฟล์สเปก",
      target: "ห้อง OC-BigPickle",
      prompt: "อ่านไฟล์ /Users/dompsk/OpenBot/Shared/Transfers/2026-12-02_notify-spec.md แล้วเขียนโค้ดตามแผนนั้นให้ครบ พร้อมทดสอบรัน"
    ),
    GuidePromptTemplate(
      id: "p4",
      title: "4. สั่ง Code Review หาบั๊ก & ช่องโหว่",
      target: "ห้อง OC-Iceman",
      prompt: "ช่วยทำ Code Review โค้ดที่ OC-BigPickle เพิ่งเขียน เช็กเรื่อง error handling, security และ edge cases แล้วลิสต์จุดที่ต้องแก้เรียงตามความรุนแรง"
    ),
    GuidePromptTemplate(
      id: "p5",
      title: "5. ย้ายงานต่อเมื่อตัวหลักติด Rate Limit",
      target: "ห้อง OC-AutoFree",
      prompt: "ทำงานต่อจากไฟล์ /Users/dompsk/OpenBot/Shared/Transfers/2026-12-02_draft.md โดยช่วยสรุปส่วนที่เหลือให้จบ"
    ),
  ]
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

  // Navigation & Compact State
  @Published var selectedTab: MainTab = .agents
  @Published var selectedGuideSection: GuideSection = .team
  @Published var copiedPromptId: String? = nil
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

  func copyPrompt(_ item: GuidePromptTemplate) {
    let pb = NSPasteboard.general
    pb.clearContents()
    pb.setString(item.prompt, forType: .string)
    withAnimation(.spring(response: 0.25, dampingFraction: 0.78)) {
      copiedPromptId = item.id
    }
    DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) { [weak self] in
      guard let self, self.copiedPromptId == item.id else { return }
      withAnimation(.easeOut(duration: 0.2)) {
        self.copiedPromptId = nil
      }
    }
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

func openPathInFinder(_ path: String) {
  NSWorkspace.shared.open(URL(fileURLWithPath: path))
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

// MARK: - Agent Row Card

struct AgentGlassRow: View {
  let agent: OpenBotAgent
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
            .font(.system(size: 9.5, weight: .medium, design: .monospaced))
            .foregroundStyle(Color.white.opacity(0.75))
            .lineLimit(1)
            .truncationMode(.middle)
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

      if isCompactNow {
        summaryCard
        compactActionBar
          .transition(.opacity.combined(with: .move(edge: .top)))
      } else {
        glassTabPicker

        if store.selectedTab == .agents {
          summaryCard
          agentsScrollSection
            .transition(.opacity)
        } else {
          guideSection
            .transition(.opacity)
        }
      }

      Divider()
        .overlay(Color.white.opacity(0.12))
      footerSection
    }
    .padding(isCompactNow ? 12 : 14)
    .frame(width: isCompactNow ? 332 : 388)
  }

  // MARK: Header

  private var headerSection: some View {
    HStack(alignment: .center, spacing: 6) {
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
        .font(.system(size: 10, weight: .medium, design: .monospaced))
        .foregroundStyle(Color.white.opacity(0.45))

      // Guide quick button
      Button {
        if store.isCompact {
          store.selectedTab = .guide
          store.onCompactToggled?(false)
        } else {
          withAnimation(.spring(response: 0.28, dampingFraction: 0.78)) {
            store.selectedTab = (store.selectedTab == .guide) ? .agents : .guide
          }
        }
      } label: {
        Image(systemName: store.selectedTab == .guide && !store.isCompact ? "book.fill" : "book.closed")
          .font(.system(size: 10, weight: .semibold))
          .foregroundStyle(
            store.selectedTab == .guide && !store.isCompact
              ? Color.white
              : Color.white.opacity(0.78)
          )
          .frame(width: 24, height: 24)
          .background(glassCircleBackground(active: store.selectedTab == .guide && !store.isCompact))
      }
      .buttonStyle(BouncyButtonStyle())
      .focusEffectDisabled()
      .help("เปิด/ปิด คู่มือใช้งาน OpenBot")

      // Compact / Expand toggle
      Button {
        store.onCompactToggled?(!store.isCompact)
      } label: {
        Image(systemName: store.isCompact ? "arrow.up.left.and.arrow.down.right" : "arrow.down.right.and.arrow.up.left")
          .font(.system(size: 9.5, weight: .semibold))
          .foregroundStyle(Color.white.opacity(0.78))
          .frame(width: 24, height: 24)
          .background(glassCircleBackground(active: false))
      }
      .buttonStyle(BouncyButtonStyle())
      .focusEffectDisabled()
      .help(store.isCompact ? "ขยายเป็นโหมดเต็ม" : "ย่อเป็นโหมดกะทัดรัด")

      // Refresh
      Button {
        store.refresh()
      } label: {
        Image(systemName: "arrow.clockwise")
          .font(.system(size: 10, weight: .semibold))
          .foregroundStyle(Color.white.opacity(0.78))
          .rotationEffect(.degrees(store.isRefreshing ? 360 : 0))
          .animation(
            store.isRefreshing
              ? .linear(duration: 0.7).repeatForever(autoreverses: false)
              : .default,
            value: store.isRefreshing
          )
          .frame(width: 24, height: 24)
          .background(glassCircleBackground(active: false))
      }
      .buttonStyle(BouncyButtonStyle())
      .focusEffectDisabled()
      .help("รีเฟรชข้อมูล")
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

  // MARK: OCQuota-Style Glass Tab Picker

  private var glassTabPicker: some View {
    HStack(spacing: 4) {
      ForEach(MainTab.allCases) { tab in
        let isSelected = store.selectedTab == tab
        let label = tab == .agents ? "Agents (\(snap.agents.count))" : tab.rawValue
        Button {
          withAnimation(.spring(response: 0.28, dampingFraction: 0.76)) {
            store.selectedTab = tab
          }
        } label: {
          HStack(spacing: 5) {
            Image(systemName: tab == .agents ? "person.3" : "book.closed")
              .font(.system(size: 10, weight: .semibold))
            Text(label)
              .font(.system(size: 11.5, weight: isSelected ? .semibold : .medium, design: .rounded))
          }
          .foregroundStyle(isSelected ? .white : .secondary)
          .frame(maxWidth: .infinity)
          .padding(.vertical, 6)
          .background(
            Group {
              if isSelected {
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                  .fill(
                    LinearGradient(
                      colors: [Color.white.opacity(0.20), Color.white.opacity(0.09)],
                      startPoint: .top,
                      endPoint: .bottom
                    )
                  )
                  .overlay(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                      .strokeBorder(Color.white.opacity(0.24), lineWidth: 0.75)
                  )
                  .shadow(color: Color.black.opacity(0.22), radius: 4, x: 0, y: 2)
              }
            }
          )
        }
        .buttonStyle(BouncyButtonStyle(pressedScale: 0.96))
        .focusEffectDisabled()
      }
    }
    .padding(3)
    .background(Color.white.opacity(0.055), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    .overlay(
      RoundedRectangle(cornerRadius: 12, style: .continuous)
        .strokeBorder(Color.white.opacity(0.11), lineWidth: 0.75)
    )
  }

  // MARK: Compact Action Strip

  private var compactActionBar: some View {
    let working = snap.agents.filter(\.isWorking).count
    return HStack(spacing: 6) {
      HStack(spacing: 4.5) {
        ForEach(snap.agents.prefix(5)) { agent in
          Circle()
            .fill(agent.isWorking ? Color.white : Color.white.opacity(0.42))
            .frame(width: 5, height: 5)
        }
        Text(working > 0 ? "ทำงาน \(working) ตัว" : "สแตนด์บาย")
          .font(.system(size: 10.5, weight: .medium, design: .rounded))
          .foregroundStyle(.secondary)
          .lineLimit(1)
      }

      Spacer(minLength: 4)

      Button {
        store.selectedTab = .guide
        store.onCompactToggled?(false)
      } label: {
        HStack(spacing: 3.5) {
          Image(systemName: "book.closed")
            .font(.system(size: 9, weight: .semibold))
          Text("คู่มือ")
            .font(.system(size: 10.5, weight: .semibold, design: .rounded))
        }
        .foregroundStyle(Color.white.opacity(0.86))
        .padding(.horizontal, 8)
        .padding(.vertical, 3.5)
        .background(glassPillBackground)
      }
      .buttonStyle(BouncyButtonStyle())
      .focusEffectDisabled()

      Button {
        store.selectedTab = .agents
        store.onCompactToggled?(false)
      } label: {
        HStack(spacing: 3.5) {
          Text("Agents (\(snap.agents.count))")
            .font(.system(size: 10.5, weight: .semibold, design: .rounded))
          Image(systemName: "chevron.down")
            .font(.system(size: 8, weight: .bold))
        }
        .foregroundStyle(Color.white.opacity(0.86))
        .padding(.horizontal, 8)
        .padding(.vertical, 3.5)
        .background(glassPillBackground)
      }
      .buttonStyle(BouncyButtonStyle())
      .focusEffectDisabled()
    }
    .padding(.horizontal, 2)
  }

  // MARK: Summary Card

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

  // MARK: Scrollable Agents List (handles 22+ agents smoothly)

  private var agentsScrollSection: some View {
    ScrollView(.vertical, showsIndicators: false) {
      VStack(spacing: 6.5) {
        ForEach(snap.agents) { agent in
          AgentGlassRow(
            agent: agent,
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
      .padding(.vertical, 1)
    }
    .frame(height: 292)
  }

  // MARK: Interactive Guide Section

  private var guideSection: some View {
    VStack(alignment: .leading, spacing: 8) {
      // Sub-section selector pills
      HStack(spacing: 5) {
        ForEach(GuideSection.allCases) { sec in
          let active = store.selectedGuideSection == sec
          Button {
            withAnimation(.spring(response: 0.28, dampingFraction: 0.78)) {
              store.selectedGuideSection = sec
            }
          } label: {
            Text(sec.rawValue)
              .font(.system(size: 10.5, weight: active ? .semibold : .medium, design: .rounded))
              .foregroundStyle(active ? Color.white : Color.white.opacity(0.58))
              .frame(maxWidth: .infinity)
              .padding(.vertical, 5)
              .background(
                Capsule()
                  .fill(active ? Color.white.opacity(0.16) : Color.white.opacity(0.05))
              )
              .overlay(
                Capsule()
                  .strokeBorder(Color.white.opacity(active ? 0.26 : 0.09), lineWidth: 0.7)
              )
          }
          .buttonStyle(BouncyButtonStyle(pressedScale: 0.95))
          .focusEffectDisabled()
        }
      }

      ScrollView(.vertical, showsIndicators: false) {
        VStack(alignment: .leading, spacing: 9) {
          switch store.selectedGuideSection {
          case .team:
            guideTeamView
          case .playbooks:
            guidePlaybooksView
          case .prompts:
            guidePromptsView
          case .setup:
            guideSetupView
          }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 2)
      }
      .frame(height: 382)
    }
  }

  // Guide Tab 1: 22-Agent Roster
  private var guideTeamView: some View {
    VStack(alignment: .leading, spacing: 8) {
      ForEach(OpenBotGuideData.teamGroups) { group in
        VStack(alignment: .leading, spacing: 6) {
          HStack(spacing: 6) {
            Circle()
              .fill(group.dotColor)
              .frame(width: 7, height: 7)
            Text(group.title)
              .font(.system(size: 11.5, weight: .bold, design: .rounded))
              .foregroundStyle(Color.white.opacity(0.94))
            Spacer()
            Text(group.badge)
              .font(.system(size: 9.5, weight: .medium, design: .rounded))
              .foregroundStyle(group.dotColor)
              .padding(.horizontal, 6)
              .padding(.vertical, 2)
              .background(group.dotColor.opacity(0.14), in: Capsule())
          }

          VStack(alignment: .leading, spacing: 5) {
            ForEach(group.members) { m in
              VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 5) {
                  Text(m.name)
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                    .foregroundStyle(Color.white.opacity(0.92))
                  Spacer(minLength: 4)
                  Text(m.model)
                    .font(.system(size: 9, design: .monospaced))
                    .foregroundStyle(Color.white.opacity(0.50))
                    .lineLimit(1)
                }
                Text(m.role)
                  .font(.system(size: 10.5, design: .rounded))
                  .foregroundStyle(Color.white.opacity(0.62))
                  .fixedSize(horizontal: false, vertical: true)
              }
              .padding(.vertical, 3)
              if m.id != group.members.last?.id {
                Divider().overlay(Color.white.opacity(0.06))
              }
            }
          }
        }
        .padding(10)
        .background(glassSurfaceBackground(cornerRadius: 12))
      }
    }
  }

  // Guide Tab 2: Multi-Agent Playbooks
  private var guidePlaybooksView: some View {
    VStack(alignment: .leading, spacing: 8) {
      Text("แบ่งงานตามความถนัด แล้วส่งต่อไฟล์ผ่าน Shared/Transfers/ ตั้งชื่อเป็น YYYY-MM-DD_ชื่องาน.md")
        .font(.system(size: 10.5, design: .rounded))
        .foregroundStyle(Color.white.opacity(0.65))
        .padding(.horizontal, 2)

      ForEach(OpenBotGuideData.playbooks) { pb in
        VStack(alignment: .leading, spacing: 7) {
          Text(pb.title)
            .font(.system(size: 11.5, weight: .bold, design: .rounded))
            .foregroundStyle(Color.white.opacity(0.94))

          // Flow chips
          HStack(spacing: 4) {
            ForEach(Array(pb.steps.enumerated()), id: \.offset) { idx, step in
              Text(step.replacingOccurrences(of: "OC-", with: ""))
                .font(.system(size: 9.5, weight: .semibold, design: .rounded))
                .foregroundStyle(Color.white.opacity(0.90))
                .padding(.horizontal, 6)
                .padding(.vertical, 3)
                .background(Color.white.opacity(0.10), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                .lineLimit(1)
              if idx < pb.steps.count - 1 {
                Image(systemName: "arrow.right")
                  .font(.system(size: 8, weight: .bold))
                  .foregroundStyle(Color.white.opacity(0.45))
              }
            }
          }

          Text(pb.detail)
            .font(.system(size: 10.5, design: .rounded))
            .foregroundStyle(Color.white.opacity(0.62))
            .fixedSize(horizontal: false, vertical: true)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(glassSurfaceBackground(cornerRadius: 12))
      }
    }
  }

  // Guide Tab 3: Copyable Prompt Templates
  private var guidePromptsView: some View {
    VStack(alignment: .leading, spacing: 8) {
      ForEach(OpenBotGuideData.prompts) { item in
        let isCopied = store.copiedPromptId == item.id
        VStack(alignment: .leading, spacing: 6) {
          HStack(spacing: 6) {
            VStack(alignment: .leading, spacing: 1) {
              Text(item.title)
                .font(.system(size: 11, weight: .bold, design: .rounded))
                .foregroundStyle(Color.white.opacity(0.94))
              Text(item.target)
                .font(.system(size: 9.5, design: .rounded))
                .foregroundStyle(Color.white.opacity(0.48))
            }
            Spacer()
            Button {
              store.copyPrompt(item)
            } label: {
              HStack(spacing: 3) {
                Image(systemName: isCopied ? "checkmark" : "doc.on.doc")
                  .font(.system(size: 9, weight: .semibold))
                Text(isCopied ? "คัดลอกแล้ว" : "คัดลอก")
                  .font(.system(size: 10, weight: .semibold, design: .rounded))
              }
              .foregroundStyle(isCopied ? Color.white : Color.white.opacity(0.85))
              .padding(.horizontal, 8)
              .padding(.vertical, 4)
              .background(
                Capsule().fill(isCopied ? Color.white.opacity(0.24) : Color.white.opacity(0.09))
              )
              .overlay(
                Capsule().strokeBorder(Color.white.opacity(0.18), lineWidth: 0.7)
              )
            }
            .buttonStyle(BouncyButtonStyle())
            .focusEffectDisabled()
          }

          Text(item.prompt)
            .font(.system(size: 10.5, design: .rounded))
            .foregroundStyle(Color.white.opacity(0.74))
            .fixedSize(horizontal: false, vertical: true)
            .padding(8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.black.opacity(0.32), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
        .padding(10)
        .background(glassSurfaceBackground(cornerRadius: 12))
      }
    }
  }

  // Guide Tab 4: Structure, Settings, Quota Tip & Safety Rules
  private var guideSetupView: some View {
    VStack(alignment: .leading, spacing: 8) {
      // Quick Folder Actions
      VStack(alignment: .leading, spacing: 6) {
        Text("โฟลเดอร์สำคัญ (กดเปิดได้เลย)")
          .font(.system(size: 11.5, weight: .bold, design: .rounded))
          .foregroundStyle(Color.white.opacity(0.94))

        HStack(spacing: 6) {
          Button {
            openPathInFinder("/Users/dompsk/OpenBot/Shared/Transfers")
          } label: {
            Label("Transfers/", systemImage: "folder")
              .font(.system(size: 10.5, weight: .medium, design: .rounded))
              .foregroundStyle(Color.white.opacity(0.9))
              .padding(.horizontal, 9)
              .padding(.vertical, 5)
              .background(glassPillBackground)
          }
          .buttonStyle(BouncyButtonStyle())
          .focusEffectDisabled()

          Button {
            openPathInFinder("/Users/dompsk/OpenBot/Shared")
          } label: {
            Label("Shared/", systemImage: "folder.badge.gearshape")
              .font(.system(size: 10.5, weight: .medium, design: .rounded))
              .foregroundStyle(Color.white.opacity(0.9))
              .padding(.horizontal, 9)
              .padding(.vertical, 5)
              .background(glassPillBackground)
          }
          .buttonStyle(BouncyButtonStyle())
          .focusEffectDisabled()

          Button {
            openPathInFinder("/Users/dompsk/OpenBot/Shared/OPENBOT_GUIDE.md")
          } label: {
            Label("ไฟล์เต็ม .md", systemImage: "doc.text")
              .font(.system(size: 10.5, weight: .medium, design: .rounded))
              .foregroundStyle(Color.white.opacity(0.9))
              .padding(.horizontal, 9)
              .padding(.vertical, 5)
              .background(glassPillBackground)
          }
          .buttonStyle(BouncyButtonStyle())
          .focusEffectDisabled()
        }
      }
      .padding(10)
      .frame(maxWidth: .infinity, alignment: .leading)
      .background(glassSurfaceBackground(cornerRadius: 12))

      // Quota & Settings Tips
      VStack(alignment: .leading, spacing: 5) {
        Text("ทิปบริหารโควต้า & ตั้งค่าสำคัญ")
          .font(.system(size: 11.5, weight: .bold, design: .rounded))
          .foregroundStyle(Color.white.opacity(0.94))
        guideBullet("ใช้กลุ่ม OC-* (ฟรี 100%) ร่างงาน/โค้ดให้เสร็จ 80–90% แล้วค่อยให้ Gemi-NeonLow ขัดเกลา")
        guideBullet("Backup models: ตั้งเป็น openrouter/free หรือ beam-free กันสะดุดตอนติด Rate Limit")
        guideBullet("Title & Description: สำคัญมาก เพราะ Discord Orchestrator ใช้อ่านตอนจ่ายงาน")
        guideBullet("MCP Servers: เพิ่มใน Settings → MCP (filesystem, fetch, playwright, context7, Composio)")
        guideBullet("Routines: ตั้ง 08:00 ให้ Particle1+Tidepool สรุปข่าว, ศุกร์ 18:00 ให้ Flint40B สรุปงาน")
      }
      .padding(10)
      .frame(maxWidth: .infinity, alignment: .leading)
      .background(glassSurfaceBackground(cornerRadius: 12))

      // Safety Rules
      VStack(alignment: .leading, spacing: 5) {
        HStack(spacing: 5) {
          Image(systemName: "shield.lefthalf.filled")
            .font(.system(size: 10.5))
            .foregroundStyle(alertCoral)
          Text("กฎความปลอดภัย & การดูแลรักษา")
            .font(.system(size: 11.5, weight: .bold, design: .rounded))
            .foregroundStyle(Color.white.opacity(0.94))
        }
        guideBullet("ห้ามแก้ openbot.db ขณะแอป OpenBot เปิดอยู่ (ปิดแอปและสำรอง .bak ก่อนเสมอ)")
        guideBullet("ห้ามใส่ API Key / รหัสผ่านลงในแชตหรือ AGENTS.md")
        guideBullet("เคลียร์ Transfers/ เดือนละครั้ง ย้ายไฟล์เก่าเข้า Transfers/Archive/")
        guideBullet("สำรองข้อมูลสำคัญ 2 จุด: ~/OpenBot/ และ Application Support/OpenBot/openbot.db")
      }
      .padding(10)
      .frame(maxWidth: .infinity, alignment: .leading)
      .background(glassSurfaceBackground(cornerRadius: 12))
    }
  }

  private func guideBullet(_ text: String) -> some View {
    HStack(alignment: .top, spacing: 6) {
      Text("•")
        .font(.system(size: 10.5, weight: .bold))
        .foregroundStyle(Color.white.opacity(0.45))
      Text(text)
        .font(.system(size: 10.5, design: .rounded))
        .foregroundStyle(Color.white.opacity(0.70))
        .fixedSize(horizontal: false, vertical: true)
    }
  }

  // MARK: Footer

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

  // MARK: Glass Surfaces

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

  private func glassCircleBackground(active: Bool) -> some View {
    Circle()
      .fill(
        LinearGradient(
          colors: active
            ? [Color.white.opacity(0.22), Color.white.opacity(0.10)]
            : [Color.white.opacity(0.09), Color.white.opacity(0.04)],
          startPoint: .top,
          endPoint: .bottom
        )
      )
      .overlay(
        Circle()
          .strokeBorder(Color.white.opacity(active ? 0.28 : 0.13), lineWidth: 0.75)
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

// MARK: - DropNotch Liquid Wrapper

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

    let openContentWidth: CGFloat = isCompactNow ? 332 : 388
    let openShellWidth: CGFloat = openContentWidth + earOpen * 2
    let closedShellWidth: CGFloat = max(116, store.menuAnchorWidth)
    let targetHeight: CGFloat = isCompactNow ? compactHeight : expandedHeight

    let shellWidth: CGFloat = shown ? openShellWidth : closedShellWidth
    let shellHeight: CGFloat = shown ? targetHeight : 10
    let currentEar: CGFloat = shown ? earOpen : earClosed
    let currentBot: CGFloat = shown ? botOpen : botClosed

    VStack(spacing: 0) {
      ZStack(alignment: .top) {
        GlassBackground(material: .hudWindow)

        LinearGradient(
          colors: [
            Color.black.opacity(0.92),
            Color(red: 0.02, green: 0.02, blue: 0.025).opacity(0.95),
          ],
          startPoint: .top,
          endPoint: .bottom
        )
        .allowsHitTesting(false)

        LinearGradient(
          colors: [
            Color.white.opacity(0.07),
            Color.clear,
          ],
          startPoint: .top,
          endPoint: UnitPoint(x: 0.5, y: 0.18)
        )
        .allowsHitTesting(false)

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

// MARK: - AppKit Window & Hover Tracking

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
  private var resizeWorkItem: DispatchWorkItem?
  private var refreshTimer: Timer?
  private var globalClickMonitor: Any?
  private var localKeyMonitor: Any?

  private let panelWidth: CGFloat = 452
  private let expandedContentHeight: CGFloat = 548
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
      if let panel = dropdownPanel {
        positionDropdown(panel, heightOverride: expandedContentHeight + 36)
      }
      withAnimation(.spring(response: 0.34, dampingFraction: 0.76)) {
        store.isCompact = false
      }
    } else {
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

  private func ensurePanel() -> KeyablePanel {
    if let existing = dropdownPanel {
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

    store.menuDropdownShown = false
    store.menuContentRevealed = false
    panel.orderFront(nil)
    if activatePanel {
      panel.makeKey()
    }
    panel.contentView?.layoutSubtreeIfNeeded()

    let openWork = DispatchWorkItem { [weak self] in
      guard let self else { return }
      withAnimation(.spring(response: 0.44, dampingFraction: 0.74, blendDuration: 0.1)) {
        self.store.menuDropdownShown = true
      }
    }
    openAnimWorkItem = openWork
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.016, execute: openWork)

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
