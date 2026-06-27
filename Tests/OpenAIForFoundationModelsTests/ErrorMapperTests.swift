// OpenAIForFoundationModels
// SPDX-License-Identifier: Apache-2.0

import Foundation
import FoundationModels
import Testing

@testable import OpenAICompatAPI
@testable import OpenAIForFoundationModels

@Suite struct ErrorMapperTests {
  @Test func rateLimitMapsWithRetryAfter() throws {
    let api = APIError(message: "slow down", statusCode: 429, retryAfter: 30)
    guard case LanguageModelError.rateLimited(let details) = ErrorMapper.map(api) else {
      Issue.record("expected rateLimited")
      return
    }
    #expect(details.resetDate != nil)
  }

  @Test func contextLengthMapsToContextSizeExceeded() throws {
    let api = APIError(message: "maximum context length exceeded", code: "context_length_exceeded", statusCode: 400)
    if case LanguageModelError.contextSizeExceeded = ErrorMapper.map(api) {
      // expected
    } else {
      Issue.record("expected contextSizeExceeded")
    }
  }

  @Test func authMapsToMissingCredential() throws {
    let api = APIError(message: "bad key", code: "invalid_api_key", statusCode: 401)
    #expect(ErrorMapper.map(api) as? OpenAIError == .missingCredential)
  }

  @Test func extraBodyCollisionMapsToTypedError() throws {
    let mapped = ErrorMapper.map(RequestError.extraBodyKeyCollision("model"))
    #expect(mapped as? OpenAIError == .extraBodyKeyCollision("model"))
  }

  @Test func unmappedErrorSurfacesRaw() throws {
    let api = APIError(message: "teapot", type: "im_a_teapot", statusCode: 418)
    #expect(ErrorMapper.map(api) as? APIError == api)
  }
}

@Suite struct OpenAIImageTests {
  @Test func encodesCGImageToDataURL() throws {
    let image = try OpenAIImage(cgImage: makeTestImage())
    #expect(image.mediaType == "image/jpeg")
    #expect(image.dataURL.hasPrefix("data:image/jpeg;base64,"))
    if case .imageURL(let url, _) = image.imageURLPart {
      #expect(url == image.dataURL)
    } else {
      Issue.record("expected imageURL part")
    }
  }

  @Test func downscalesOversizedImage() throws {
    let image = try OpenAIImage(cgImage: makeTestImage(width: 4000, height: 4000))
    #expect(image.data.count <= OpenAIImage.maxByteCount)
  }
}
