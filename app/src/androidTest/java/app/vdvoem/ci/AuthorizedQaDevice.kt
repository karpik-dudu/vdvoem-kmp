package app.vdvoem.ci

import androidx.test.platform.app.InstrumentationRegistry

/** Mutating UI scenarios require an explicit device opt-in, never a published serial. */
internal fun authorizedDeviceSerial(): String =
    InstrumentationRegistry.getArguments().getString("qaDeviceSerial")
        ?.takeIf { it.isNotBlank() }
        ?: throw AssertionError("Pass -e qaDeviceSerial <authorized-device-serial> for this QA-only UI scenario")
