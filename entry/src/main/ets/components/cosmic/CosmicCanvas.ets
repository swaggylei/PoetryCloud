import { Dynasty } from '../../model/Dynasty'
import { Poet } from '../../model/Poet'
import { Poem } from '../../model/Poem'
import { CosmicCoordinator } from '../../common/utils/CosmicCoordinator'
import { CosmicConstants } from '../../common/constants/CosmicConstants'
import { ParticleSystem } from './ParticleSystem'
import { GalaxyRenderer } from './GalaxyRenderer'
import { StarType, PlanetType } from '../../model/CosmicEntity'

// 背景星点共用的颜色通道，避免逐帧重复转换为十六进制
const BYTE_HEX: string[] = []
for (let i: number = 0; i < 256; i++) {
  BYTE_HEX.push(i.toString(16).padStart(2, '0'))
}

/**
 * 宇宙画布 — 主渲染引擎
 * 分层渲染星空、星云、星系、恒星、行星
 * 使用 Canvas 2D + 60fps 动画循环
 */
@Component
export struct CosmicCanvas {
  @ObjectLink coordinator: CosmicCoordinator
  @ObjectLink viewModel: CosmosCanvasDataProvider
  @Prop showStars: boolean = true
  @Prop showPlanets: boolean = true

  /** Canvas 渲染上下文 */
  private settings: RenderingContextSettings = new RenderingContextSettings(true)
  private ctx: CanvasRenderingContext2D = new CanvasRenderingContext2D(this.settings)

  /** Canvas 实际尺寸 */
  @State private canvasWidth: number = 360
  @State private canvasHeight: number = 780

  /** 子渲染器 */
  private galaxyRenderer: GalaxyRenderer = new GalaxyRenderer()
  private backgroundStars: ParticleSystem = new ParticleSystem()

  /** 渲染循环 */
  private animationTimer: number = -1
  private lastFrameTime: number = 0
  private frameCount: number = 0

  /** 预渲染缓存：背景星星（不每帧重算） */
  private bgStarsCached: boolean = false

  aboutToAppear(): void {
    this.backgroundStars.initialize(CosmicConstants.BACKGROUND_STAR_COUNT, () =>
      ParticleSystem.createBackgroundStar()
    )
  }

  aboutToDisappear(): void {
    this.stopRenderLoop()
  }

  /**
   * 启动 60fps 渲染循环
   */
  startRenderLoop(): void {
    this.lastFrameTime = Date.now()
    this.animationTimer = setInterval(() => {
      const now = Date.now()
      const dt = Math.min((now - this.lastFrameTime) / 1000, 0.1) // 防止大帧跳跃
      this.lastFrameTime = now
      this.renderFrame(dt)
      this.frameCount++
    }, CosmicConstants.FRAME_INTERVAL)
  }

  /**
   * 停止渲染循环
   */
  stopRenderLoop(): void {
    if (this.animationTimer !== -1) {
      clearInterval(this.animationTimer)
      this.animationTimer = -1
    }
  }

  /**
   * 渲染一帧
   */
  renderFrame(dt: number): void {
    const ctx = this.ctx
    const w = this.canvasWidth
    const h = this.canvasHeight

    // 更新投影器视口
    this.coordinator.viewportWidth = w
    this.coordinator.viewportHeight = h

    // 清空画布
    ctx.clearRect(0, 0, w, h)

    // === 第1层：深层空间背景 ===
    this.renderDeepSpace(ctx, w, h)

    // === 第2层：星云气体 ===
    this.renderNebulae(ctx, dt)

    // === 第3层：星系 ===
    const galaxies = this.viewModel.getAllGalaxies()
    for (const galaxy of galaxies) {
      this.galaxyRenderer.renderGalaxy(ctx, galaxy, this.coordinator, dt)
    }

    // === 第4层：恒星 ===
    if (this.showStars) {
      const zoomLevel = this.coordinator.getZoomLevel()
      if (zoomLevel > CosmicConstants.LOD_STARS_VISIBLE) {
        const stars = this.viewModel.getAllStars()
        for (const star of stars) {
          this.renderStar(ctx, star)
        }
      }
    }

    // === 第5层：行星 ===
    if (this.showPlanets) {
      const zoomLevel = this.coordinator.getZoomLevel()
      if (zoomLevel > CosmicConstants.LOD_PLANETS_VISIBLE) {
        const planets = this.viewModel.getAllPlanets()
        for (const planet of planets) {
          this.renderPlanet(ctx, planet, dt)
        }
      }
    }

    // === 第6层：人气星云 ===
    this.renderPopularityNebulae(ctx, dt)

    // === 第7层：标签 ===
    const zoomLevel = this.coordinator.getZoomLevel()
    if (zoomLevel > CosmicConstants.LOD_LABELS_VISIBLE) {
      this.renderLabels(ctx, galaxies)
    }
  }

  /**
   * 第1层：深层星空背景（星云美学）
   */
  private renderDeepSpace(
    ctx: CanvasRenderingContext2D,
    w: number, h: number
  ): void {
    // 深空渐变背景（黑蓝→深紫→暗青）
    const bgGrad = ctx.createLinearGradient(0, 0, w, h)
    bgGrad.addColorStop(0, '#030212')
    bgGrad.addColorStop(0.3, '#06081E')
    bgGrad.addColorStop(0.6, '#04061A')
    bgGrad.addColorStop(1, '#020515')
    ctx.fillStyle = bgGrad
    ctx.fillRect(0, 0, w, h)

    // 大尺度柔光星云（固定在屏幕上，营造"夜空有云"感）
    const time = Date.now() * 0.00003
    const bigNebulae: BigNebula[] = [
      { x: w * 0.15, y: h * 0.25, r: w * 0.45, color: '#5533AA', alpha: 0.09 },
      { x: w * 0.78, y: h * 0.55, r: w * 0.38, color: '#3355AA', alpha: 0.08 },
      { x: w * 0.45, y: h * 0.72, r: w * 0.50, color: '#883366', alpha: 0.07 },
      { x: w * 0.62, y: h * 0.18, r: w * 0.35, color: '#447788', alpha: 0.10 },
      { x: w * 0.08, y: h * 0.70, r: w * 0.42, color: '#664488', alpha: 0.08 },
      { x: w * 0.88, y: h * 0.85, r: w * 0.30, color: '#5566AA', alpha: 0.09 },
    ]

    for (const neb of bigNebulae) {
      const driftX = Math.sin(time + neb.x * 0.01) * 12
      const driftY = Math.cos(time + neb.y * 0.01) * 14
      const g = ctx.createRadialGradient(
        neb.x + driftX, neb.y + driftY, neb.r * 0.05,
        neb.x + driftX, neb.y + driftY, neb.r
      )
      g.addColorStop(0, neb.color + '33')
      g.addColorStop(0.3, neb.color + '15')
      g.addColorStop(0.6, neb.color + '06')
      g.addColorStop(1, 'transparent')
      ctx.beginPath()
      ctx.fillStyle = g
      ctx.arc(neb.x + driftX, neb.y + driftY, neb.r, 0, Math.PI * 2)
      ctx.fill()
    }

    // 背景星点共用同一帧的闪烁时间
    const twinkleTime: number = Date.now() * 0.0015
    const camX = this.coordinator.cameraX
    const camY = this.coordinator.cameraY
    for (let i = 0; i < 2800; i++) {
      const seed = i * 7919 + 17
      // 闪烁 + 颜色变化
      const twinkle = 0.4 + 0.6 * Math.sin(twinkleTime + seed * 0.001)
      const brightness = 0.15 + ((seed % 85) / 100) * 0.85
      const alpha = Math.floor(brightness * twinkle * 255)
      if (alpha < 20) continue

      let sx = ((seed * 6271 + 31) % 10000) / 10000 * w
      let sy = ((seed * 5323 + 41) % 10000) / 10000 * h

      // 视差偏移
      const parallax = 0.02 + ((seed % 100) / 100) * 0.06
      sx = ((sx - camX * parallax) % w + w) % w
      sy = ((sy - camY * parallax) % h + h) % h

      // 颜色：大部分白+蓝白+少量暖色
      const colorRoll = seed % 10
      let r: number, g: number, b: number
      if (colorRoll < 5) { r = 255; g = 255; b = 255 }
      else if (colorRoll < 8) { r = 190; g = 210; b = 255 }
      else if (colorRoll < 9) { r = 255; g = 235; b = 200 }
      else { r = 255; g = 200; b = 200 }

      const rr: string = BYTE_HEX[Math.floor(r * brightness * twinkle)]
      const gg: string = BYTE_HEX[Math.floor(g * brightness * twinkle)]
      const bb: string = BYTE_HEX[Math.floor(b * brightness * twinkle)]
      ctx.fillStyle = '#' + rr + gg + bb

      const size = 0.3 + ((seed % 30) / 30) * 1.8
      ctx.fillRect(sx, sy, size, size)
    }

    this.bgStarsCached = true
  }

  /**
   * 第2层：星云气体 — 散布在宇宙中的独立彩色星云团
   * 不作为星系光晕，而是深空装饰，衬托星系的清晰形状
   */
  private renderNebulae(
    ctx: CanvasRenderingContext2D,
    _dt: number
  ): void {
    const w = this.coordinator.viewportWidth
    const h = this.coordinator.viewportHeight
    const time = Date.now() * 0.00006

    // 散布的独立星云团（纯粹的深空装饰）
    const freeNebulae: NebulaPosition[] = [
      { x: w * 0.18, y: h * 0.22, color: '#7755CC', size: 160 },
      { x: w * 0.72, y: h * 0.58, color: '#3366BB', size: 140 },
      { x: w * 0.48, y: h * 0.78, color: '#CC5588', size: 130 },
      { x: w * 0.82, y: h * 0.15, color: '#449999', size: 110 },
      { x: w * 0.35, y: h * 0.45, color: '#9966AA', size: 100 },
      { x: w * 0.08, y: h * 0.85, color: '#5577AA', size: 120 },
      { x: w * 0.62, y: h * 0.92, color: '#884488', size: 105 },
      { x: w * 0.92, y: h * 0.42, color: '#6677CC', size: 115 },
    ]

    for (const neb of freeNebulae) {
      const driftX = Math.sin(time * 5 + neb.x * 0.02) * 22
      const driftY = Math.cos(time * 7 + neb.y * 0.02) * 18
      const g = ctx.createRadialGradient(
        neb.x + driftX, neb.y + driftY, neb.size * 0.03,
        neb.x + driftX, neb.y + driftY, neb.size
      )
      g.addColorStop(0, neb.color + '28')
      g.addColorStop(0.3, neb.color + '12')
      g.addColorStop(0.6, neb.color + '05')
      g.addColorStop(1, 'transparent')
      ctx.beginPath()
      ctx.fillStyle = g
      ctx.arc(neb.x + driftX, neb.y + driftY, neb.size, 0, Math.PI * 2)
      ctx.fill()
    }
  }

  /**
   * 第4层：恒星渲染
   */
  private renderStar(
    ctx: CanvasRenderingContext2D,
    star: Poet
  ): void {
    const projected = this.coordinator.project3Dto2D(
      star.positionX, star.positionY, star.positionZ
    )
    const sx = projected[0]
    const sy = projected[1]
    const scale = projected[2]

    // 视锥裁剪
    const margin = 60
    if (sx < -margin || sx > this.canvasWidth + margin ||
      sy < -margin || sy > this.canvasHeight + margin) {
      return
    }

    const radius = Math.max(1.5, star.size * scale)

    // 光晕
    const glowRadius = radius * 3
    const glow = ctx.createRadialGradient(sx, sy, radius * 0.3, sx, sy, glowRadius)
    glow.addColorStop(0, star.glowColor)
    glow.addColorStop(0.5, star.glowColor + '55')
    glow.addColorStop(1, 'transparent')

    ctx.beginPath()
    ctx.fillStyle = glow
    ctx.arc(sx, sy, glowRadius, 0, Math.PI * 2)
    ctx.fill()

    // 星核
    const core = ctx.createRadialGradient(sx, sy, 0, sx, sy, radius)
    core.addColorStop(0, '#FFFFFF')
    core.addColorStop(0.3, star.color)
    core.addColorStop(1, star.glowColor + 'AA')

    ctx.beginPath()
    ctx.fillStyle = core
    ctx.arc(sx, sy, radius, 0, Math.PI * 2)
    ctx.fill()

    // 超巨星闪烁效果
    if (star.starType === StarType.SUPERGIANT) {
      const twinkle = 0.4 + 0.6 * Math.sin(Date.now() * 0.003 + star.id * 1.7)
      const pulseGlow = ctx.createRadialGradient(sx, sy, radius, sx, sy, radius * 4)
      pulseGlow.addColorStop(0, `rgba(255, 255, 255, ${twinkle * 0.25})`)
      pulseGlow.addColorStop(1, 'transparent')

      ctx.beginPath()
      ctx.fillStyle = pulseGlow
      ctx.arc(sx, sy, radius * 4, 0, Math.PI * 2)
      ctx.fill()
    }

    // 中子星快速脉冲
    if (star.starType === StarType.NEUTRON) {
      const pulse = 0.3 + 0.7 * Math.abs(Math.sin(Date.now() * 0.01 + star.id))
      const pulseRing = ctx.createRadialGradient(sx, sy, radius, sx, sy, radius * 2.5)
      pulseRing.addColorStop(0, `rgba(200, 220, 255, ${pulse * 0.5})`)
      pulseRing.addColorStop(1, 'transparent')

      ctx.beginPath()
      ctx.fillStyle = pulseRing
      ctx.arc(sx, sy, radius * 2.5, 0, Math.PI * 2)
      ctx.fill()
    }
  }

  /**
   * 第5层：行星渲染
   */
  private renderPlanet(
    ctx: CanvasRenderingContext2D,
    planet: Poem,
    _dt: number
  ): void {
    const planetProjected = this.coordinator.project3Dto2D(
      planet.positionX, planet.positionY, planet.positionZ
    )
    const px = planetProjected[0]
    const py = planetProjected[1]
    const scale = planetProjected[2]

    const margin = 40
    if (px < -margin || px > this.canvasWidth + margin ||
      py < -margin || py > this.canvasHeight + margin) {
      return
    }

    const radius = Math.max(2, planet.size * scale * 0.7)

    // 大气光晕
    const atmo = ctx.createRadialGradient(px, py, radius * 0.8, px, py, radius * 2)
    atmo.addColorStop(0, 'transparent')
    atmo.addColorStop(0.6, planet.glowColor + '55')
    atmo.addColorStop(1, 'transparent')

    ctx.beginPath()
    ctx.fillStyle = atmo
    ctx.arc(px, py, radius * 2, 0, Math.PI * 2)
    ctx.fill()

    // 行星表面
    const surface = ctx.createRadialGradient(
      px - radius * 0.25, py - radius * 0.25, 0,
      px, py, radius
    )
    surface.addColorStop(0, '#FFFFFF44')
    surface.addColorStop(0.4, planet.color)
    surface.addColorStop(1, planet.color + '88')

    ctx.beginPath()
    ctx.fillStyle = surface
    ctx.arc(px, py, radius, 0, Math.PI * 2)
    ctx.fill()

    // 气态巨行星 — 加上光环
    if (planet.planetType === PlanetType.GAS_GIANT ||
      planet.planetType === PlanetType.USER_PLANET) {
      ctx.beginPath()
      ctx.strokeStyle = planet.glowColor + '88'
      ctx.lineWidth = Math.max(1, radius * 0.3)
      ctx.ellipse(px, py, radius * 1.8, radius * 0.35, 0.3, 0, Math.PI * 2)
      ctx.stroke()
    }

    // 用户行星 — 彩虹闪烁效果
    if (planet.planetType === PlanetType.USER_PLANET) {
      const shimmer = 0.3 + 0.7 * Math.abs(Math.sin(Date.now() * 0.002 + planet.id))
      const shimmerRing = ctx.createRadialGradient(px, py, radius, px, py, radius * 2.2)
      const hue = (Date.now() * 0.05 + planet.id * 30) % 360
      shimmerRing.addColorStop(0, `hsla(${hue}, 80%, 60%, ${shimmer * 0.3})`)
      shimmerRing.addColorStop(1, 'transparent')

      ctx.beginPath()
      ctx.fillStyle = shimmerRing
      ctx.arc(px, py, radius * 2.2, 0, Math.PI * 2)
      ctx.fill()
    }
  }

  /**
   * 第6层：人气星云
   */
  private renderPopularityNebulae(
    ctx: CanvasRenderingContext2D,
    _dt: number
  ): void {
    // 根据点赞排行，在热门诗词区域渲染明亮星云
    // 后续 Phase 5 会从 RankingEngine 获取数据
    // 这里先渲染占位效果
  }

  /**
   * 第7层：星系名称标签
   */
  private renderLabels(
    ctx: CanvasRenderingContext2D,
    galaxies: Dynasty[]
  ): void {
    let labelCount = 0
    const maxLabels = CosmicConstants.MAX_LABELS

    for (const galaxy of galaxies) {
      if (labelCount >= maxLabels) break

      const projected = this.coordinator.project3Dto2D(
        galaxy.positionX, galaxy.positionY, galaxy.positionZ
      )
      const gx = projected[0]
      const gy = projected[1]
      const scale = projected[2]

      // 只显示屏幕内的星系标签
      if (gx < 20 || gx > this.canvasWidth - 20 ||
        gy < 60 || gy > this.canvasHeight - 20) {
        continue
      }

      const fontSize = Math.max(10, Math.min(16, 14 * scale * 1.5))

      ctx.font = `bold ${fontSize}px sans-serif`
      ctx.textAlign = 'center'
      ctx.textBaseline = 'bottom'

      const labelY = gy - galaxy.size * scale * 1.2

      // 描边
      ctx.strokeStyle = 'rgba(5, 5, 24, 0.75)'
      ctx.lineWidth = 3
      ctx.strokeText(galaxy.name, gx, labelY)

      // 填充
      ctx.fillStyle = galaxy.glowColor
      ctx.fillText(galaxy.name, gx, labelY)

      labelCount++
    }
  }

  build() {
    Canvas(this.ctx)
      .width('100%')
      .height('100%')
      .onReady(() => {
        this.startRenderLoop()
      })
      .onAreaChange((_oldArea: Area, newArea: Area) => {
        this.canvasWidth = newArea.width as number
        this.canvasHeight = newArea.height as number
        this.coordinator.viewportWidth = this.canvasWidth
        this.coordinator.viewportHeight = this.canvasHeight
      })
  }
}

/**
 * CosmicCanvas 数据提供者接口
 */
interface NebulaPosition {
  x: number
  y: number
  color: string
  size: number
}

interface BigNebula {
  x: number
  y: number
  r: number
  color: string
  alpha: number
}

export interface CosmosCanvasDataProvider {
  getAllGalaxies(): Dynasty[]
  getAllStars(): Poet[]
  getAllPlanets(): Poem[]
}
