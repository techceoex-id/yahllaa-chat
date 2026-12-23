/*
 * Copyright 2026 UTD Software Solutions.
 *
 * Licensed under the Apache License, Version 2.0 (the "License");
 * you may not use this file except in compliance with the License.
 * You may obtain a copy of the License at
 *
 *     http://www.apache.org/licenses/LICENSE-2.0
 *
 * Unless required by applicable law or agreed to in writing, software
 * distributed under the License is distributed on an "AS IS" BASIS,
 * WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
 * See the License for the specific language governing permissions and
 * limitations under the License.
 */


package io.utd.media.plugin

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertTrue

/** Stands in for `org.webrtc.CameraEnumerationAndroid` of the UTD audio library. */
object FakeCameraLibrary {
  @Volatile var last = -1

  @JvmStatic
  fun setUtdMinFramerate(minFps: Int) {
    last = minFps
  }
}

/** A library whose setter fails. */
object ThrowingCameraLibrary {
  @JvmStatic
  fun setUtdMinFramerate(minFps: Int) {
    throw IllegalStateException("native failure")
  }
}

/** A library without the setting (the stock one). */
object StockCameraLibrary

class UtdmCameraChannelTest {
  @Test
  fun `the minimum reaches the library and the answer is true`() {
    assertTrue(UtdmCameraChannel.setMinFrameRate(FakeCameraLibrary::class.java.name, 24))
    assertEquals(24, FakeCameraLibrary.last)
    assertTrue(UtdmCameraChannel.setMinFrameRate(FakeCameraLibrary::class.java.name, 0))
    assertEquals(0, FakeCameraLibrary.last)
  }

  @Test
  fun `a library without the setter answers false`() {
    assertFalse(UtdmCameraChannel.setMinFrameRate(StockCameraLibrary::class.java.name, 24))
  }

  @Test
  fun `a missing class answers false`() {
    assertFalse(UtdmCameraChannel.setMinFrameRate("org.webrtc.NoSuchClassAnywhere", 24))
  }

  @Test
  fun `a setter that throws answers false and nothing escapes`() {
    assertFalse(UtdmCameraChannel.setMinFrameRate(ThrowingCameraLibrary::class.java.name, 24))
  }
}
