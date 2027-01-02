// -----------------------------------------------------------------------------
// Copyright © 2026 GigaRip LLC.
//
// Licensed under the MIT License or the Apache License, Version 2.0, at your
// option. See LICENSE-MIT and LICENSE-APACHE in the repository root.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// -----------------------------------------------------------------------------


import Foundation
import Testing
@testable import SN15C

struct FaceSizeTests {
    /// A 14-inch MacBook Pro at its default resolution: 1512 by 982 points on a panel of
    /// about 302 by 196 millimeters.
    private static let laptop: CGFloat = 1512 / 302.0

    /// A size setting with nothing stored, on a display of a density and with room to spare.
    private func faceSize(
        pointsPerMillimeter: CGFloat = laptop, room: CGSize = CGSize(width: 4000, height: 4000)
    ) -> (FaceSize, UserDefaults) {
        let defaults = UserDefaults(suiteName: "FaceSizeTests-\(UUID().uuidString)")!
        return (FaceSize(defaults: defaults, pointsPerMillimeter: pointsPerMillimeter, room: room), defaults)
    }

    @Test func itStartsAtActualSize() {
        let (size, defaults) = faceSize()
        #expect(size.multiple == 1)
        #expect(abs(size.current - 1) < 0.0001)
        // Starting there is not a choice, so nothing is stored.
        #expect(defaults.object(forKey: FaceSize.defaultsKey) == nil)
    }

    @Test func actualSizeIsAsWideAsTheRealCalculator() {
        let (size, _) = faceSize()
        // 128 millimeters at 1512 points in 302 millimeters is 640.8 points.
        #expect(size.size.width == 641)
        #expect(abs(size.size.width / Self.laptop - FaceSize.realWidth) < 0.1)
        // The height keeps the face's own proportions.
        #expect(size.size.height == (FaceSize.layout.height * size.scale).rounded())
    }

    @Test func aSizeIsThatMultipleOfTheRealOne() {
        let (size, _) = faceSize()
        for step in FaceSize.steps {
            size.choose(step)
            #expect(abs(size.current - step) < 0.0001)
            let width = (FaceSize.realWidth * Self.laptop * CGFloat(step)).rounded()
            #expect(size.size.width == width)
        }
    }

    @Test func theSameSizeIsFewerPointsOnACoarserDisplay() {
        // A 27-inch 5K display: 2560 points across 596.7 millimeters.
        let (laptop, _) = faceSize()
        let (desktop, _) = faceSize(pointsPerMillimeter: 2560 / 596.7)
        #expect(desktop.size.width == 549)
        #expect(desktop.size.width < laptop.size.width)
    }

    @Test func aChoiceIsKept() {
        let (size, defaults) = faceSize()
        size.choose(1.5)
        #expect(defaults.double(forKey: FaceSize.defaultsKey) == 1.5)
        #expect(FaceSize(defaults: defaults).multiple == 1.5)
    }

    @Test func largerAndSmallerStepFromTheSizeInEffect() {
        let (size, _) = faceSize()
        #expect(size.larger == 1.25)
        #expect(size.smaller == 0.75)

        size.choose(0.5)
        #expect(size.smaller == nil)
        size.choose(3)
        #expect(size.larger == nil)
    }

    @Test func aSizeThatDoesNotFitIsNotOfferedAndIsHeldToTheDisplay() {
        // A display with room for a little over twice the real size.
        let (size, _) = faceSize(room: CGSize(width: 1512, height: 1000))
        #expect(size.fits(2))
        #expect(!size.fits(2.5))
        size.choose(2)
        #expect(size.larger == nil)

        // A size chosen on a larger display is drawn as large as this one allows.
        size.choose(3)
        #expect(size.size.height == 1000)
        #expect(size.size.width <= 1512)
        #expect(size.smaller == 2)
    }

    @Test func densityComesFromTheDisplaysDiagonal() {
        let upright = FaceSize.pointsPerMillimeter(
            points: CGSize(width: 1512, height: 982), millimeters: CGSize(width: 302, height: 196))
        let turned = FaceSize.pointsPerMillimeter(
            points: CGSize(width: 982, height: 1512), millimeters: CGSize(width: 302, height: 196))
        #expect(upright != nil && abs(upright! - 5.006) < 0.01)
        #expect(upright == turned)
        #expect(FaceSize.pointsPerMillimeter(points: CGSize(width: 1512, height: 982), millimeters: .zero) == nil)
    }

    @Test func sizesAreNamedAsPercentages() {
        #expect(FaceSize.steps.map(FaceSize.name) == ["50%", "75%", "Actual Size", "125%", "150%", "175%", "200%", "250%", "300%"])
    }
}
