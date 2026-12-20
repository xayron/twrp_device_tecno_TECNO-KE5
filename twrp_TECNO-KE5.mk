#
# Copyright (C) 2022 The Android Open Source Project
# Copyright (C) 2026 TECNO KE5-GL TWRP Tree
#
# SPDX-License-Identifier: Apache-2.0
#

$(call inherit-product, $(SRC_TARGET_DIR)/product/aosp_base_telephony.mk)

# Inherit TWRP common configuration
$(call inherit-product, vendor/twrp/config/common.mk)

# Inherit from TECNO-KE5 device
$(call inherit-product, device/tecno/TECNO-KE5/device.mk)

PRODUCT_DEVICE := TECNO-KE5
PRODUCT_NAME := twrp_TECNO-KE5
PRODUCT_BRAND := TECNO
PRODUCT_MODEL := TECNO KE5
PRODUCT_MANUFACTURER := tecno

PRODUCT_GMS_CLIENTID_BASE := android-transsion-tecno-rev1

PRODUCT_BUILD_PROP_OVERRIDES += \
    PRIVATE_BUILD_DESC="full_ke5_h6123go-user 10 QP1A.190711.020 63442 release-keys"

BUILD_FINGERPRINT := TECNO/KE5-GL/TECNO-KE5:10/QP1A.190711.020/ABC-GL-220822V553:user/release-keys
