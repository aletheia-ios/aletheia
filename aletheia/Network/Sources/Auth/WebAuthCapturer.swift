//
//  WebAuthCapturer.swift
//  aletheia
//
//  Created by Angelo Carasig on 5/8/2026.
//

import Foundation
import Observation
import UIKit
import WebKit

enum CaptureFailure: DescribableError {
    case timedOut
    case cancelled

    var errorDescription: String? {
        switch self {
        case .timedOut: "Verification Timed Out"
        case .cancelled: "Verification Cancelled"
        }
    }

    var failureReason: String? {
        switch self {
        case .timedOut: "The source's checks didn't finish in time. Try again in a moment."
        case .cancelled: "Verification was closed before it finished."
        }
    }
}

@MainActor
final class WebAuthCapturer: NSObject, AuthCapturing {
    private let presenter: AuthPresenter
    private let log: AppLog

    private var continuation: CheckedContinuation<SourceCredential, Error>?
    private var dataStore: WKWebsiteDataStore?
    private var page: WebPage?
    private var specification: AuthSpecification?
    private var userAgent = Constants.Network.userAgent
    private var timeoutTask: Task<Void, Never>?
    private var pollTask: Task<Void, Never>?
    private var loadTask: Task<Void, Never>?
    private var presented = false
    private var sawWidget = false
    private var suppressed = false
    private var holding = false
    private var holdingSince: ContinuousClock.Instant?
    private var wallAnswered = false
    private var startedAt: ContinuousClock.Instant?

    private var queue: Task<Void, Never>?

    private static let idleTimeoutSeconds = 10
    private static let workingTimeoutSeconds = 60

    private static let humanTimeoutSeconds = 300

    private static let stallSeconds = 15

    private static let pollInterval: Duration = .milliseconds(300)

    nonisolated init(presenter: AuthPresenter, log: AppLog) {
        self.presenter = presenter
        self.log = log
        super.init()
    }

    func capture(for specification: AuthSpecification) async throws -> SourceCredential {
        let previous = queue
        let capture = Task { @MainActor [weak self] in
            await previous?.value
            guard let self else { throw CaptureFailure.cancelled }
            return try await self.perform(specification)
        }

        queue = Task { _ = try? await capture.value }
        return try await capture.value
    }

    private func perform(_ specification: AuthSpecification) async throws -> SourceCredential {
        try await withCheckedThrowingContinuation { continuation in
            self.continuation = continuation
            self.specification = specification
            begin(specification)
        }
    }

    private func begin(_ specification: AuthSpecification) {
        sawWidget = false
        suppressed = false
        holding = false
        holdingSince = nil
        startedAt = ContinuousClock.now
        AuthInterlude.began()

        log.log("credential capture started", level: .debug, category: .auth)

        let dataStore = WKWebsiteDataStore.nonPersistent()
        self.dataStore = dataStore
        dataStore.httpCookieStore.add(self)

        self.userAgent = specification.userAgent ?? Constants.Network.userAgent

        var configuration = WebPage.Configuration()
        configuration.websiteDataStore = dataStore

        wallAnswered = false
        let page = WebPage(
            configuration: configuration,
            navigationDecider: ResponseWatcher { [weak self] response in
                guard let self, isWall(response) else { return }
                wallAnswered = true
            })
        if let declared = specification.userAgent {
            page.customUserAgent = declared
        }
        self.page = page

        guard specification.wall == .challenge || UIApplication.shared.applicationState == .active
        else {
            log.log("\(host) login capture needs the app in front", category: .auth)
            fail(.timedOut)
            return
        }

        guard presenter.mount(page) else {
            log.log("\(host) no foreground scene to render the challenge in", category: .auth)
            fail(.timedOut)
            return
        }
        watchFirstLoad(page.load(URLRequest(url: specification.challengeURL)))

        startPolling(dataStore.httpCookieStore)
        trackNavigation()

        timeoutTask?.cancel()
        timeoutTask = Task { [weak self] in
            guard specification.wall == .challenge else {
                try? await Task.sleep(for: .seconds(Self.humanTimeoutSeconds))
                guard !Task.isCancelled else { return }
                self?.fail(.timedOut)
                return
            }

            try? await Task.sleep(for: .seconds(Self.idleTimeoutSeconds))
            guard !Task.isCancelled, let self, self.continuation != nil else { return }

            guard holding || sawWidget || presented else {
                log.log(
                    "\(host) nothing served in \(Self.idleTimeoutSeconds)s - this wall isn't challenging",
                    category: .auth)
                fail(.timedOut)
                return
            }

            try? await Task.sleep(
                for: .seconds(Self.workingTimeoutSeconds - Self.idleTimeoutSeconds))
            guard !Task.isCancelled else { return }
            self.fail(.timedOut)
        }
    }

    private func isWall(_ response: HTTPURLResponse) -> Bool {
        if response.value(forHTTPHeaderField: "cf-mitigated")?.lowercased() == "challenge" {
            return true
        }
        return !(200..<300).contains(response.statusCode)
    }

    private func watchFirstLoad(_ navigations: some AsyncSequence<WebPage.NavigationEvent, any Error>)
    {
        loadTask?.cancel()
        loadTask = Task { [weak self] in
            var finished = false
            do {
                for try await event in navigations where event == .finished { finished = true }
            } catch {
                return
            }
            guard finished, !Task.isCancelled, let self, continuation != nil else { return }
            guard specification?.wall == .challenge, !wallAnswered else { return }

            guard await !isChallengeDocument() else { return }
            if let store = dataStore?.httpCookieStore { await evaluate(store) }

            guard !Task.isCancelled, continuation != nil else { return }
            log.log(
                "\(host) no wall answered - this host isn't challenging (\(elapsed))",
                category: .auth)
            fail(.timedOut)
        }
    }

    private func matches(host: String, cookie: HTTPCookie) -> Bool {
        let domain =
            cookie.domain.hasPrefix(".") ? String(cookie.domain.dropFirst()) : cookie.domain
        return host == domain || host.hasSuffix(".\(domain)")
    }

    private func startPolling(_ cookieStore: WKHTTPCookieStore) {
        pollTask?.cancel()
        pollTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: Self.pollInterval)
                guard !Task.isCancelled, let self, self.continuation != nil else { return }
                await self.evaluate(cookieStore)
                await self.escalate()
            }
        }
    }

    private func trackNavigation() {
        guard let page else { return }
        withObservationTracking {
            _ = page.url
            _ = page.isLoading
        } onChange: { [weak self] in
            guard let self else { return }
            Task { @MainActor in
                self.handleNavigation()
            }
        }
    }

    private func handleNavigation() {
        guard continuation != nil, let cookieStore = dataStore?.httpCookieStore else { return }
        startPolling(cookieStore)
        trackNavigation()
    }

    private func evaluate(_ cookieStore: WKHTTPCookieStore) async {
        guard continuation != nil, let specification else { return }
        let host = specification.challengeURL.host() ?? ""

        var required: [String] = []
        var optional: [String] = []
        var metas: [(name: String, header: String)] = []
        for requirement in specification.requirements {
            switch requirement {
            case .cookie(let name, let isOptional):
                if isOptional { optional.append(name) } else { required.append(name) }
            case .meta(let name, let header):
                metas.append((name, header))
            }
        }
        guard !required.isEmpty || !metas.isEmpty else { return }

        if await isChallengeDocument() {
            if !holding {
                holding = true
                holdingSince = ContinuousClock.now
                log.log("challenge pending - \(elapsed)", level: .debug, category: .auth)
            }
            return
        }

        let jar = await withCheckedContinuation { continuation in
            cookieStore.getAllCookies { continuation.resume(returning: $0) }
        }

        let cookies = jar.filter { matches(host: host, cookie: $0) }

        var captured: [String: String] = [:]
        var expiries: [Date] = []
        for name in required {
            guard let cookie = cookies.first(where: { $0.name == name }) else { return }
            captured[name] = cookie.value
            if let expiry = cookie.expiresDate { expiries.append(expiry) }
        }
        for name in optional {
            guard let cookie = cookies.first(where: { $0.name == name }) else { continue }
            captured[name] = cookie.value
            if let expiry = cookie.expiresDate { expiries.append(expiry) }
        }

        var headers: [String: String] = [:]
        for meta in metas {
            guard let value = await content(ofMeta: meta.name), !value.isEmpty else { return }
            headers[meta.header] = value
        }

        finish(
            .success(
                SourceCredential(
                    cookies: captured,
                    headers: headers.isEmpty ? nil : headers,
                    userAgent: await liveUserAgent(),
                    expiresAt: expiries.min(),
                    capturedDate: Date()
                )))
    }

    private func liveUserAgent() async -> String {
        guard let page else { return userAgent }
        let result = try? await page.callJavaScript(
            "return navigator.userAgent", contentWorld: .page)
        guard let live = result as? String, !live.isEmpty else { return userAgent }

        return live
    }

    private func isChallengeDocument() async -> Bool {
        guard let page else { return false }
        let script = """
            if (window._cf_chl_opt !== undefined) { return true }
            if (document.title.trim() === 'Just a moment...') { return true }
            return document.body?.textContent?.includes('Ray ID is') === true
            """
        let result = try? await page.callJavaScript(script, contentWorld: .page)
        return result as? Bool ?? false
    }

    private func content(ofMeta name: String) async -> String? {
        guard let page else { return nil }
        let script =
            "return document.querySelector('meta[name=\"' + name + '\"]')?.getAttribute('content') ?? null"
        let result = try? await page.callJavaScript(
            script, arguments: ["name": name], contentWorld: .page)
        return result as? String
    }

    private func escalate() async {
        guard !presented,
            continuation != nil,
            let specification, specification.interactive,
            let reason = await escalation()
        else { return }

        guard UIApplication.shared.applicationState == .active else {
            if !suppressed {
                suppressed = true
                log.log("\(host) capture continuing without a window", category: .auth)
            }
            return
        }

        presented = true
        log.log("\(host) auth window raised - \(reason) (\(elapsed))", category: .auth)
        presenter.show(maneuver: specification.maneuver) { [weak self] in
            self?.fail(.cancelled)
        }

        timeoutTask?.cancel()
        timeoutTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(Self.humanTimeoutSeconds))
            guard !Task.isCancelled else { return }
            self?.fail(.timedOut)
        }
    }

    private func escalation() async -> String? {
        if specification?.wall == .login { return "login" }

        guard let tell = await awaitingHuman() else {
            guard let holdingSince,
                ContinuousClock.now - holdingSince > .seconds(Self.stallSeconds)
            else { return nil }
            return "challenge has not settled in \(Self.stallSeconds)s"
        }

        if !sawWidget {
            sawWidget = true
            log.log("\(host) interactive challenge detected - \(tell) (\(elapsed))", category: .auth)
        }
        return "widget on screen - \(tell)"
    }

    private func awaitingHuman() async -> String? {
        guard let page else { return nil }
        let script = """
            if (!window.__aletheiaWatching) {
                window.__aletheiaWatching = true
                window.__aletheiaInteractive = false
                addEventListener("message", ({ data }) => {
                    if (data?.source === "cloudflare-challenge" && data?.event === "interactiveBegin") {
                        window.__aletheiaInteractive = true
                    }
                })
            }
            if (window.__aletheiaInteractive) { return "interactiveBegin" }

            const visible = (element) => {
                const box = element.getBoundingClientRect()
                return box.width > 4 && box.height > 4
            }
            const frames = document.querySelectorAll('iframe[src*="challenges.cloudflare.com"]')
            if (Array.from(frames).some(visible)) { return "turnstile iframe" }
            const box = document.querySelector('input[type="checkbox"][aria-label*="Verify you are human" i]')
            return box !== null && visible(box) ? "checkbox" : null
            """
        let result = try? await page.callJavaScript(script, contentWorld: .page)
        return result as? String
    }

    private func fail(_ error: CaptureFailure) {
        finish(.failure(error))
    }

    private var host: String {
        "[\(specification?.challengeURL.host() ?? "?")]"
    }

    private var elapsed: String {
        guard let startedAt else { return "?" }
        return "\((ContinuousClock.now - startedAt).milliseconds)ms"
    }

    private func finish(_ result: Result<SourceCredential, Error>) {
        guard let continuation else { return }

        switch result {
        case .success:
            log.log("\(host) credential capture completed - \(elapsed)", category: .auth)
        case .failure(let error):
            log.log("\(host) credential capture failed - \(error) (\(elapsed))", category: .auth)
        }

        self.continuation = nil
        AuthInterlude.ended()
        timeoutTask?.cancel()
        timeoutTask = nil
        pollTask?.cancel()
        pollTask = nil
        loadTask?.cancel()
        loadTask = nil
        dataStore?.httpCookieStore.remove(self)
        if presented {
            presented = false
            presenter.hide()
        }
        presenter.unmount()
        page = nil
        dataStore = nil
        continuation.resume(with: result)
    }
}

private struct ResponseWatcher: WebPage.NavigationDeciding {
    let onResponse: @MainActor (HTTPURLResponse) -> Void

    func decidePolicy(for response: WebPage.NavigationResponse) async -> WKNavigationResponsePolicy {
        if let http = response.response as? HTTPURLResponse {
            await onResponse(http)
        }
        return .allow
    }
}

extension WebAuthCapturer: WKHTTPCookieStoreObserver {
    func cookiesDidChange(in cookieStore: WKHTTPCookieStore) {
        Task { [weak self] in
            await self?.evaluate(cookieStore)
        }
    }
}
