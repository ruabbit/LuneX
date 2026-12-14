@preconcurrency import CoreMedia
import Foundation
import VideoToolbox

protocol VideoIDRRequesting: Sendable {
    func requestIDR() async throws
}

struct SessionControlVideoIDRRequester: VideoIDRRequesting {
    let sessionID: UUID
    let provider: any SessionControlProvider

    func requestIDR() async throws {
        try await provider.requestIDR(sessionID: sessionID)
    }
}

enum VideoDecodePipelineError: Error, Equatable, Sendable, CustomStringConvertible {
    case invalidFrameRate(Int)
    case codecMismatch(expected: NegotiatedVideoCodec, received: NegotiatedVideoCodec)
    case stopped
    case submissionInvalidated

    var description: String {
        switch self {
        case let .invalidFrameRate(frameRate):
            return "Video frame rate \(frameRate) cannot be represented by CoreMedia."
        case let .codecMismatch(expected, received):
            return "Video access unit codec \(received.rawValue) does not match \(expected.rawValue)."
        case .stopped:
            return "The video decode pipeline has already stopped."
        case .submissionInvalidated:
            return "The video submission was invalidated by a lifecycle transition."
        }
    }
}

enum VideoDecodeRecoveryReason: Equatable, Sendable {
    case missingInitialIDR
    case packetLoss(VideoFrameLossReason)
    case colorMetadataChanged
    case malformedIDR
    case decoderFrameDropped
    case decoderFailure(VideoDecoderError)
    case lifecycleResume
}

enum VideoDecodePipelineDropReason: Equatable, Sendable {
    case awaitingIDR
    case lifecyclePaused
}

enum VideoDecodePipelineResult: Equatable, Sendable {
    case submitted(frameIndex: UInt32, generation: UInt64, replacedSession: Bool)
    case recoveryRequested(VideoDecodeRecoveryReason)
    case dropped(frameIndex: UInt32, reason: VideoDecodePipelineDropReason)
    case packetDiscarded(VideoPacketDiscardReason)
    case ignored
}

struct VideoDecodePipelineSnapshot: Equatable, Sendable {
    var activeDecoderGeneration: UInt64?
    var isAwaitingIDR: Bool
    var hasOutstandingIDRRequest: Bool
    var isStopped: Bool
    var isLifecyclePaused: Bool
    var sessionCreationCount: UInt64
    var decoderResetCount: UInt64
    var formatChangeCount: UInt64
    var colorMetadataChangeCount: UInt64
    var idrRequestCount: UInt64
    var idrRequestFailureCount: UInt64
    var submittedAccessUnitCount: UInt64
    var decodedFrameCount: UInt64
    var droppedAccessUnitCount: UInt64
    var decoderDroppedFrameCount: UInt64
    var decoderFailureCount: UInt64
    var teardownCount: UInt64
    var lifecyclePauseCount: UInt64
    var lifecycleResumeCount: UInt64
    var assembledAccessUnitCount: UInt64 = 0
    var frameLossEventCount: UInt64 = 0
    var lastFrameLossReason: VideoFrameLossReason?
}

protocol VideoDecodePipelineSnapshotProviding: Sendable {
    func videoDecodePipelineSnapshot() async -> VideoDecodePipelineSnapshot
}

actor VideoDecodePipeline {
    typealias DecoderEventSink = @Sendable (VideoDecoderEvent) -> Void

    private enum IDRRequestState: Equatable {
        case idle
        case sending
        case sent(at: UInt64)
    }

    private static let idrRetryIntervalNanoseconds: UInt64 = 500_000_000
    private let uptimeNanoseconds: @Sendable () -> UInt64
    private let decoder: VideoDecoder
    private let parameterSetParser: VideoParameterSetParser
    private let idrRequester: any VideoIDRRequesting
    private let eventBridge: VideoDecodePipelineEventBridge
    private var configuration: NegotiatedVideoStreamConfiguration
    private var lastParameterSets: VideoParameterSets?
    private var lastSessionColorMetadata: VideoColorMetadata?
    private var activeDecoderGeneration: UInt64?
    private var isAwaitingIDR = true
    private var idrRequestState = IDRRequestState.idle
    private var hasOutstandingIDRRequest: Bool { idrRequestState != .idle }
    private var allowsLifecycleResumeIDRRetry = false
    private var isStopped = false
    private var isLifecyclePaused = false
    private var lifecycleToken: UInt64 = 0
    private var recoveryGeneration: UInt64 = 0
    private var sessionCreationCount: UInt64 = 0
    private var decoderResetCount: UInt64 = 0
    private var formatChangeCount: UInt64 = 0
    private var colorMetadataChangeCount: UInt64 = 0
    private var idrRequestCount: UInt64 = 0
    private var idrRequestFailureCount: UInt64 = 0
    private var submittedAccessUnitCount: UInt64 = 0
    private var decodedFrameCount: UInt64 = 0
    private var droppedAccessUnitCount: UInt64 = 0
    private var decoderDroppedFrameCount: UInt64 = 0
    private var decoderFailureCount: UInt64 = 0
    private var teardownCount: UInt64 = 0
    private var lifecyclePauseCount: UInt64 = 0
    private var lifecycleResumeCount: UInt64 = 0
    private var assembledAccessUnitCount: UInt64 = 0
    private var frameLossEventCount: UInt64 = 0
    private var lastFrameLossReason: VideoFrameLossReason?

    static func make(
        configuration: NegotiatedVideoStreamConfiguration,
        idrRequester: any VideoIDRRequesting,
        decoderFactory: any VideoDecompressionSessionCreating =
            VideoToolboxDecompressionSessionFactory(),
        sampleBufferFactory: VideoSampleBufferFactory? = nil,
        uptimeNanoseconds: @escaping @Sendable () -> UInt64 = {
            DispatchTime.now().uptimeNanoseconds
        },
        decoderEventSink: @escaping DecoderEventSink = { _ in }
    ) throws -> VideoDecodePipeline {
        try configuration.validate()
        guard let _ = Int32(exactly: configuration.frameRate) else {
            throw VideoDecodePipelineError.invalidFrameRate(configuration.frameRate)
        }
        let bridge = VideoDecodePipelineEventBridge(downstream: decoderEventSink)
        let decoder = try VideoDecoder(
            factory: decoderFactory,
            sampleBufferFactory: sampleBufferFactory,
            eventSink: bridge.forward
        )
        let pipeline = VideoDecodePipeline(
            configuration: configuration,
            parameterSetParser: try VideoParameterSetParser(),
            decoder: decoder,
            idrRequester: idrRequester,
            uptimeNanoseconds: uptimeNanoseconds,
            eventBridge: bridge
        )
        bridge.attach(pipeline)
        return pipeline
    }

    private init(
        configuration: NegotiatedVideoStreamConfiguration,
        parameterSetParser: VideoParameterSetParser,
        decoder: VideoDecoder,
        idrRequester: any VideoIDRRequesting,
        uptimeNanoseconds: @escaping @Sendable () -> UInt64,
        eventBridge: VideoDecodePipelineEventBridge
    ) {
        self.configuration = configuration
        self.parameterSetParser = parameterSetParser
        self.decoder = decoder
        self.idrRequester = idrRequester
        self.uptimeNanoseconds = uptimeNanoseconds
        self.eventBridge = eventBridge
    }

    deinit {
        eventBridge.detach()
    }

    func consume(_ event: VideoAccessUnitAssemblyEvent) async throws -> VideoDecodePipelineResult {
        guard !isStopped else { throw VideoDecodePipelineError.stopped }
        if isLifecyclePaused {
            switch event {
            case let .accessUnit(accessUnit):
                droppedAccessUnitCount &+= 1
                return .dropped(
                    frameIndex: accessUnit.frameIndex,
                    reason: .lifecyclePaused
                )
            case .frameLost:
                return .ignored
            case let .packetDiscarded(reason):
                return .packetDiscarded(reason)
            }
        }
        switch event {
        case let .accessUnit(accessUnit):
            assembledAccessUnitCount = Self.saturatedIncrement(assembledAccessUnitCount)
            return try await submit(accessUnit)
        case let .frameLost(loss):
            frameLossEventCount = Self.saturatedIncrement(frameLossEventCount)
            lastFrameLossReason = loss.reason
            guard loss.requiresIDR else { return .ignored }
            let reason = VideoDecodeRecoveryReason.packetLoss(loss.reason)
            try await beginRecovery(reason)
            return .recoveryRequested(reason)
        case let .packetDiscarded(reason):
            return .packetDiscarded(reason)
        }
    }

    func updateColorMetadata(
        _ metadata: VideoColorMetadata
    ) async throws -> VideoDecodePipelineResult {
        guard !isStopped else { throw VideoDecodePipelineError.stopped }
        if metadata == configuration.colorMetadata {
            return .ignored
        }
        var updatedConfiguration = configuration
        updatedConfiguration.colorMetadata = metadata
        try updatedConfiguration.validate()
        configuration = updatedConfiguration
        try await beginRecovery(.colorMetadataChanged)
        return .recoveryRequested(.colorMetadataChanged)
    }

    func pauseForLifecycle() async {
        guard !isStopped, !isLifecyclePaused else { return }
        isLifecyclePaused = true
        lifecycleToken &+= 1
        recoveryGeneration &+= 1
        let hadActiveDecoder = activeDecoderGeneration != nil
        activeDecoderGeneration = nil
        isAwaitingIDR = true
        idrRequestState = .idle
        allowsLifecycleResumeIDRRetry = false
        lifecyclePauseCount &+= 1
        if hadActiveDecoder {
            await decoder.stop()
        }
    }

    func resumeAfterLifecyclePause() async throws {
        guard !isStopped else { throw VideoDecodePipelineError.stopped }
        guard isLifecyclePaused || (isAwaitingIDR && !hasOutstandingIDRRequest) else {
            return
        }
        if isLifecyclePaused {
            isLifecyclePaused = false
            lifecycleResumeCount &+= 1
            allowsLifecycleResumeIDRRetry = true
        }
        try await beginRecovery(.lifecycleResume)
    }

    func stop() async {
        guard !isStopped else { return }
        isStopped = true
        isLifecyclePaused = false
        lifecycleToken &+= 1
        recoveryGeneration &+= 1
        activeDecoderGeneration = nil
        isAwaitingIDR = true
        idrRequestState = .idle
        allowsLifecycleResumeIDRRetry = false
        lastParameterSets = nil
        lastSessionColorMetadata = nil
        teardownCount &+= 1
        await decoder.stop()
        eventBridge.detach()
    }

    func snapshot() -> VideoDecodePipelineSnapshot {
        VideoDecodePipelineSnapshot(
            activeDecoderGeneration: activeDecoderGeneration,
            isAwaitingIDR: isAwaitingIDR,
            hasOutstandingIDRRequest: hasOutstandingIDRRequest,
            isStopped: isStopped,
            isLifecyclePaused: isLifecyclePaused,
            sessionCreationCount: sessionCreationCount,
            decoderResetCount: decoderResetCount,
            formatChangeCount: formatChangeCount,
            colorMetadataChangeCount: colorMetadataChangeCount,
            idrRequestCount: idrRequestCount,
            idrRequestFailureCount: idrRequestFailureCount,
            submittedAccessUnitCount: submittedAccessUnitCount,
            decodedFrameCount: decodedFrameCount,
            droppedAccessUnitCount: droppedAccessUnitCount,
            decoderDroppedFrameCount: decoderDroppedFrameCount,
            decoderFailureCount: decoderFailureCount,
            teardownCount: teardownCount,
            lifecyclePauseCount: lifecyclePauseCount,
            lifecycleResumeCount: lifecycleResumeCount,
            assembledAccessUnitCount: assembledAccessUnitCount,
            frameLossEventCount: frameLossEventCount,
            lastFrameLossReason: lastFrameLossReason
        )
    }

    private func submit(_ accessUnit: VideoAccessUnit) async throws -> VideoDecodePipelineResult {
        guard accessUnit.codec == configuration.codec else {
            throw VideoDecodePipelineError.codecMismatch(
                expected: configuration.codec,
                received: accessUnit.codec
            )
        }
        if accessUnit.frameType == .instantaneousDecoderRefresh {
            return try await submitIDR(accessUnit)
        }
        guard !isAwaitingIDR, let generation = activeDecoderGeneration else {
            droppedAccessUnitCount &+= 1
            try await beginRecovery(.missingInitialIDR)
            return .dropped(frameIndex: accessUnit.frameIndex, reason: .awaitingIDR)
        }

        let token = lifecycleToken
        do {
            _ = try await decoder.decode(compressedSample(from: accessUnit))
            try validateSubmission(token: token)
            submittedAccessUnitCount = Self.saturatedIncrement(
                submittedAccessUnitCount
            )
            return .submitted(
                frameIndex: accessUnit.frameIndex,
                generation: generation,
                replacedSession: false
            )
        } catch let error as VideoDecoderError {
            try validateSubmission(token: token)
            if Self.isRecoverableSubmissionError(error) {
                try await beginRecovery(.decoderFailure(error))
                return .recoveryRequested(.decoderFailure(error))
            }
            try? await beginRecovery(.decoderFailure(error))
            throw error
        }
    }

    private func submitIDR(
        _ accessUnit: VideoAccessUnit
    ) async throws -> VideoDecodePipelineResult {
        let token = lifecycleToken
        recoveryGeneration &+= 1
        idrRequestState = .idle
        allowsLifecycleResumeIDRRetry = false
        let parameterSets: VideoParameterSets
        do {
            parameterSets = try parameterSetParser.parse(
                accessUnit.payload,
                codec: accessUnit.codec
            )
        } catch {
            try? await beginRecovery(.malformedIDR)
            throw error
        }

        let parameterSetsChanged = lastParameterSets != nil
            && lastParameterSets != parameterSets
        let metadataChanged = lastSessionColorMetadata != nil
            && lastSessionColorMetadata != configuration.colorMetadata
        let needsReplacement = activeDecoderGeneration == nil
            || parameterSetsChanged
            || metadataChanged
        var generation = activeDecoderGeneration

        if needsReplacement {
            let isReset = lastParameterSets != nil || lastSessionColorMetadata != nil
            do {
                let description = try VideoFormatDescriptionFactory.make(from: parameterSets)
                generation = try await decoder.replaceSession(
                    formatDescription: description,
                    colorMetadata: configuration.colorMetadata
                )
                try validateSubmission(token: token)
            } catch {
                try validateSubmission(token: token)
                try? await beginRecovery(.malformedIDR)
                throw error
            }
            sessionCreationCount &+= 1
            if isReset { decoderResetCount &+= 1 }
            if parameterSetsChanged { formatChangeCount &+= 1 }
            if metadataChanged { colorMetadataChangeCount &+= 1 }
            activeDecoderGeneration = generation
            lastParameterSets = parameterSets
            lastSessionColorMetadata = configuration.colorMetadata
        }

        guard let generation else {
            try await beginRecovery(.missingInitialIDR)
            return .dropped(frameIndex: accessUnit.frameIndex, reason: .awaitingIDR)
        }
        do {
            _ = try await decoder.decode(compressedSample(from: accessUnit))
            try validateSubmission(token: token)
            submittedAccessUnitCount = Self.saturatedIncrement(
                submittedAccessUnitCount
            )
        } catch let error as VideoDecoderError {
            try validateSubmission(token: token)
            if Self.isRecoverableSubmissionError(error) {
                try await beginRecovery(.decoderFailure(error))
                return .recoveryRequested(.decoderFailure(error))
            }
            try? await beginRecovery(.decoderFailure(error))
            throw error
        }
        isAwaitingIDR = false
        idrRequestState = .idle
        recoveryGeneration &+= 1
        return .submitted(
            frameIndex: accessUnit.frameIndex,
            generation: generation,
            replacedSession: needsReplacement
        )
    }

    private func compressedSample(from accessUnit: VideoAccessUnit) -> CompressedVideoSample {
        CompressedVideoSample(
            frameID: UInt64(accessUnit.frameIndex),
            accessUnit: accessUnit.payload,
            presentationTimeStamp: CMTime(
                value: Int64(accessUnit.rtpTimestamp),
                timescale: 90_000
            ),
            duration: CMTime(
                value: 1,
                timescale: Int32(configuration.frameRate)
            )
        )
    }

    private func beginRecovery(_ reason: VideoDecodeRecoveryReason) async throws {
        guard !isStopped else { return }
        let token = lifecycleToken
        let wasAwaitingIDR = isAwaitingIDR
        if !wasAwaitingIDR {
            recoveryGeneration &+= 1
        }
        let recovery = recoveryGeneration
        let hadActiveDecoder = activeDecoderGeneration != nil
        isAwaitingIDR = true
        // Packet loss invalidates reference frames, not the decoder or its format.
        // Keep the last presented frame and resume this session with the next IDR.
        switch reason {
        case .packetLoss, .missingInitialIDR:
            break
        case .colorMetadataChanged, .malformedIDR, .decoderFrameDropped,
             .decoderFailure, .lifecycleResume:
            activeDecoderGeneration = nil
            if hadActiveDecoder {
                await decoder.stop()
            }
        }
        guard !isStopped,
              !isLifecyclePaused,
              lifecycleToken == token,
              recoveryGeneration == recovery else { return }
        switch idrRequestState {
        case .idle:
            break
        case .sending:
            return
        case let .sent(sentAt):
            // Reliable control delivery cannot guarantee arrival of the UDP keyframe.
            // Retry only on fresh evidence that the stream still needs one.
            switch reason {
            case .missingInitialIDR, .packetLoss: break
            default: return
            }
            let now = uptimeNanoseconds()
            let retryAfterResume = reason == .missingInitialIDR && allowsLifecycleResumeIDRRetry
            guard retryAfterResume || (now >= sentAt
                && now - sentAt >= Self.idrRetryIntervalNanoseconds) else { return }
            allowsLifecycleResumeIDRRetry = false
        }
        idrRequestState = .sending
        idrRequestCount = Self.saturatedIncrement(idrRequestCount)
        do {
            try await idrRequester.requestIDR()
        } catch {
            guard !isStopped,
                  lifecycleToken == token,
                  recoveryGeneration == recovery else { return }
            idrRequestState = .idle
            idrRequestFailureCount = Self.saturatedIncrement(idrRequestFailureCount)
            throw error
        }
        guard !isStopped,
              lifecycleToken == token,
              recoveryGeneration == recovery else { return }
        idrRequestState = .sent(at: uptimeNanoseconds())
    }

    private static func isRecoverableSubmissionError(_ error: VideoDecoderError) -> Bool {
        guard case let .decodeFailed(status) = error else { return false }
        return status == kVTVideoDecoderBadDataErr || status == kVTInvalidSessionErr
    }

    private func validateSubmission(token: UInt64) throws {
        guard !isStopped else { throw VideoDecodePipelineError.stopped }
        guard lifecycleToken == token else {
            throw VideoDecodePipelineError.submissionInvalidated
        }
    }

    fileprivate func receiveDecoderEvent(_ event: VideoDecoderEvent) async {
        guard !isStopped else { return }
        switch event {
        case let .frame(frame) where frame.generation == activeDecoderGeneration:
            decodedFrameCount = Self.saturatedIncrement(decodedFrameCount)
        case let .frameDropped(generation, _, _)
            where generation == activeDecoderGeneration:
            decoderDroppedFrameCount &+= 1
            try? await beginRecovery(.decoderFrameDropped)
        case let .failure(failure)
            where failure.generation == activeDecoderGeneration && failure.frameID != nil:
            decoderFailureCount &+= 1
            // Synchronous submission failures are already handled by submit/submitIDR.
            // Starting a second recovery here can race that path's decoder teardown.
            switch failure.error {
            case .callbackFailed, .callbackMissingImageBuffer:
                try? await beginRecovery(.decoderFailure(failure.error))
            default:
                break
            }
        case .sessionStarted, .frame, .frameDropped, .failure, .sessionStopped:
            break
        }
    }

    private static func saturatedIncrement(_ value: UInt64) -> UInt64 {
        value == .max ? .max : value + 1
    }
}

private final class VideoDecodePipelineEventBridge: @unchecked Sendable {
    private let lock = NSLock()
    private let downstream: VideoDecodePipeline.DecoderEventSink
    private weak var pipeline: VideoDecodePipeline?

    init(downstream: @escaping VideoDecodePipeline.DecoderEventSink) {
        self.downstream = downstream
    }

    func attach(_ pipeline: VideoDecodePipeline) {
        lock.withLock {
            self.pipeline = pipeline
        }
    }

    func detach() {
        lock.withLock {
            pipeline = nil
        }
    }

    func forward(_ event: VideoDecoderEvent) {
        downstream(event)
        let pipeline = lock.withLock { self.pipeline }
        guard let pipeline else { return }
        Task {
            await pipeline.receiveDecoderEvent(event)
        }
    }
}
