//
//  CosmosEffect.swift
//  Notchmeister
//
//  流光粒子星空特效
//  - 常驻环境星场（细小白蓝星点缓慢漂移 + 闪烁）
//  - 深空背景（深紫/蓝径向渐变，缓慢呼吸）
//  - 随机流星（从左/右横穿刘海）
//  - 鼠标流光尾迹（在刘海内移动时从身后喷出光粒子）
//

import AppKit
import QuartzCore

class CosmosEffect: NotchEffect {

	// MARK: - Layers

	var nebulaLayer: CAGradientLayer     // 深空背景
	var starfieldEmitter: CAEmitterLayer  // 环境星场
	var streamEmitter: CAEmitterLayer     // 鼠标流光尾迹
	var shootingStarEmitter: CAEmitterLayer // 流星

	// MARK: - State

	var lastPoint: CGPoint = .zero
	var shootingStarWorkItem: DispatchWorkItem?

	// MARK: - Init

	required init(with parentLayer: CALayer, in parentView: NSView, of parentWindow: NSWindow) {
		self.nebulaLayer         = CAGradientLayer()
		self.starfieldEmitter    = CAEmitterLayer()
		self.streamEmitter       = CAEmitterLayer()
		self.shootingStarEmitter = CAEmitterLayer()

		super.init(with: parentLayer, in: parentView, of: parentWindow)
		configureSublayers()
	}

	// MARK: - Setup

	private func configureSublayers() {
		guard let parentLayer = parentLayer else { return }
		let bounds = parentLayer.bounds
		let scale  = parentLayer.contentsScale

		configureNebulaLayer(bounds: bounds, scale: scale)
		configureStarfieldEmitter(bounds: bounds, scale: scale)
		configureStreamEmitter(bounds: bounds, scale: scale)
		configureShootingStarEmitter(bounds: bounds, scale: scale)

		parentLayer.addSublayer(nebulaLayer)
		parentLayer.addSublayer(starfieldEmitter)
		parentLayer.addSublayer(streamEmitter)
		parentLayer.addSublayer(shootingStarEmitter)

		scheduleNextShootingStar()
	}

	/// 深空背景 — 径向渐变 + 缓慢呼吸动画
	private func configureNebulaLayer(bounds: CGRect, scale: CGFloat) {
		nebulaLayer.type = .radial
		nebulaLayer.colors = [
			NSColor(red: 0.06, green: 0.02, blue: 0.18, alpha: 0.95).cgColor,
			NSColor(red: 0.03, green: 0.01, blue: 0.10, alpha: 0.75).cgColor,
			NSColor.black.withAlphaComponent(0.0).cgColor
		]
		nebulaLayer.locations = [0.0, 0.55, 1.0]
		nebulaLayer.startPoint = CGPoint(x: 0.5, y: 0.5)
		nebulaLayer.endPoint   = CGPoint(x: 1.0, y: 1.0)
		nebulaLayer.frame      = bounds
		nebulaLayer.contentsScale = scale

		// 缓慢呼吸
		let breathe = CABasicAnimation(keyPath: "opacity")
		breathe.fromValue  = 0.65
		breathe.toValue    = 1.0
		breathe.duration   = 4.5
		breathe.autoreverses = true
		breathe.repeatCount = .infinity
		breathe.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
		nebulaLayer.add(breathe, forKey: "breathe")
	}

	/// 环境星场 — 矩形区域内均匀分布，缓慢漂移，随机闪烁
	private func configureStarfieldEmitter(bounds: CGRect, scale: CGFloat) {
		starfieldEmitter.emitterShape    = .rectangle
		starfieldEmitter.emitterPosition = CGPoint(x: bounds.midX, y: bounds.midY)
		starfieldEmitter.emitterSize     = bounds.size
		starfieldEmitter.renderMode      = .additive
		starfieldEmitter.contentsScale   = scale

		let sparkImage = NSImage(named: "spark")
		var dotRect    = CGRect(origin: .zero, size: CGSize(width: 10, height: 10))
		let dotCGImage = sparkImage?.cgImage(forProposedRect: &dotRect, context: nil, hints: nil)

		// 暗淡漂移星
		let dimStar          = CAEmitterCell()
		dimStar.name         = "dimStar"
		dimStar.birthRate    = 4
		dimStar.lifetime     = 7.0
		dimStar.lifetimeRange = 3.0
		dimStar.velocity     = 6
		dimStar.velocityRange = 5
		dimStar.scale        = 0.03
		dimStar.scaleRange   = 0.015
		dimStar.emissionRange = .pi * 2
		dimStar.alphaRange   = 0.5
		dimStar.alphaSpeed   = -0.05
		dimStar.redRange     = 0.1
		dimStar.blueRange    = 0.15
		dimStar.greenRange   = 0.05
		dimStar.contents     = dotCGImage
		dimStar.contentsScale = scale
		dimStar.color        = NSColor(red: 0.75, green: 0.82, blue: 1.0, alpha: 0.6).cgColor

		// 亮闪烁星
		let brightStar           = CAEmitterCell()
		brightStar.name          = "brightStar"
		brightStar.birthRate     = 1.5
		brightStar.lifetime      = 9.0
		brightStar.lifetimeRange = 4.0
		brightStar.velocity      = 3
		brightStar.velocityRange = 2
		brightStar.scale         = 0.065
		brightStar.scaleRange    = 0.03
		brightStar.emissionRange = .pi * 2
		brightStar.alphaRange    = 0.7
		brightStar.alphaSpeed    = -0.03
		brightStar.redRange      = 0.05
		brightStar.blueRange     = 0.1
		brightStar.greenRange    = 0.05
		brightStar.contents      = dotCGImage
		brightStar.contentsScale = scale
		brightStar.color         = NSColor(red: 0.92, green: 0.95, blue: 1.0, alpha: 0.85).cgColor

		starfieldEmitter.emitterCells = [dimStar, brightStar]
	}

	/// 鼠标流光尾迹 — 跟随鼠标，向运动反方向喷射光粒子
	private func configureStreamEmitter(bounds: CGRect, scale: CGFloat) {
		streamEmitter.emitterShape  = .point
		streamEmitter.emitterPosition = CGPoint(x: bounds.midX, y: bounds.midY)
		streamEmitter.renderMode    = .additive
		streamEmitter.contentsScale = scale

		let sparkImage  = NSImage(named: "spark")
		var sparkRect   = CGRect(origin: .zero, size: CGSize(width: 10, height: 40))
		let sparkCGImage = sparkImage?.cgImage(forProposedRect: &sparkRect, context: nil, hints: nil)

		let stream             = CAEmitterCell()
		stream.name            = "stream"
		stream.birthRate       = 0   // 鼠标移动时才激活
		stream.lifetime        = 0.6
		stream.lifetimeRange   = 0.25
		stream.velocity        = 50
		stream.velocityRange   = 25
		stream.scale           = 0.12
		stream.scaleRange      = 0.06
		stream.scaleSpeed      = -0.12
		stream.emissionRange   = CGFloat.pi / 5  // 较窄的扇形
		stream.spin            = 0
		stream.spinRange       = 0.5
		stream.alphaSpeed      = -1.4
		stream.alphaRange      = 0.3
		stream.redRange        = 0.15
		stream.blueRange       = 0.1
		stream.greenRange      = 0.1
		stream.contents        = sparkCGImage
		stream.contentsScale   = scale
		stream.color           = NSColor(red: 0.45, green: 0.75, blue: 1.0, alpha: 1.0).cgColor

		streamEmitter.emitterCells = [stream]
	}

	/// 流星 — 从刘海左/右边缘射入的光迹
	private func configureShootingStarEmitter(bounds: CGRect, scale: CGFloat) {
		shootingStarEmitter.emitterShape  = .point
		shootingStarEmitter.emitterPosition = CGPoint(x: bounds.minX - 5, y: bounds.midY)
		shootingStarEmitter.renderMode    = .additive
		shootingStarEmitter.contentsScale = scale

		let sparkImage  = NSImage(named: "spark")
		var sparkRect   = CGRect(origin: .zero, size: CGSize(width: 10, height: 50))
		let sparkCGImage = sparkImage?.cgImage(forProposedRect: &sparkRect, context: nil, hints: nil)

		let star             = CAEmitterCell()
		star.name            = "shootingStar"
		star.birthRate       = 0
		star.lifetime        = 0.55
		star.lifetimeRange   = 0.1
		star.velocity        = 320
		star.velocityRange   = 40
		star.scale           = 0.28
		star.scaleRange      = 0.08
		star.scaleSpeed      = -0.3
		star.emissionRange   = 0.12  // 几乎笔直
		star.alphaSpeed      = -1.8
		star.spin            = 0
		star.contents        = sparkCGImage
		star.contentsScale   = scale
		star.color           = NSColor(red: 0.88, green: 0.93, blue: 1.0, alpha: 0.95).cgColor
		star.redRange        = 0.05
		star.blueRange       = 0.05

		shootingStarEmitter.emitterCells = [star]
	}

	// MARK: - Shooting Star Scheduling

	private func scheduleNextShootingStar() {
		let delay = Double.random(in: 3.0...8.0)
		let workItem = DispatchWorkItem { [weak self] in
			self?.fireShootingStar()
		}
		shootingStarWorkItem = workItem
		DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: workItem)
	}

	private func fireShootingStar() {
		guard let parentLayer = parentLayer else { return }
		let bounds = parentLayer.bounds

		let fromLeft = Bool.random()
		let randomY  = CGFloat.random(in: bounds.minY + 5 ... bounds.maxY - 5)

		CATransaction.withActionsDisabled {
			if fromLeft {
				shootingStarEmitter.emitterPosition = CGPoint(x: bounds.minX - 8, y: randomY)
				shootingStarEmitter.emitterCells?.first?.emissionLongitude = 0          // 向右
			} else {
				shootingStarEmitter.emitterPosition = CGPoint(x: bounds.maxX + 8, y: randomY)
				shootingStarEmitter.emitterCells?.first?.emissionLongitude = .pi        // 向左
			}
			shootingStarEmitter.emitterCells?.first?.birthRate = 90
		}

		// 短暂爆发后关闭
		DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { [weak self] in
			CATransaction.withActionsDisabled {
				self?.shootingStarEmitter.emitterCells?.first?.birthRate = 0
			}
		}

		scheduleNextShootingStar()
	}

	// MARK: - Mouse Events

	override func mouseEntered(at point: CGPoint, underNotch: Bool) {
		lastPoint = point
	}

	override func mouseMoved(at point: CGPoint, underNotch: Bool) {
		CATransaction.withActionsDisabled {
			streamEmitter.emitterPosition = point

			if underNotch {
				let dx    = point.x - lastPoint.x
				let dy    = point.y - lastPoint.y
				let speed = sqrt(dx * dx + dy * dy)

				if speed > 1.5 {
					// 朝运动方向的反方向喷射
					let angle = atan2(dy, dx) + .pi
					streamEmitter.emitterCells?.first?.emissionLongitude = angle
					let normalizedSpeed = Float(min(speed / 18.0, 1.0))
					streamEmitter.emitterCells?.first?.birthRate = normalizedSpeed * 55
				} else {
					streamEmitter.emitterCells?.first?.birthRate = 0
				}
			} else {
				streamEmitter.emitterCells?.first?.birthRate = 0
			}
		}

		lastPoint = point
	}

	override func mouseExited(at point: CGPoint, underNotch: Bool) {
		CATransaction.withActionsDisabled {
			streamEmitter.emitterCells?.first?.birthRate = 0
		}
	}

	// MARK: - Lifecycle

	override func end() {
		shootingStarWorkItem?.cancel()
		shootingStarWorkItem = nil
	}
}
