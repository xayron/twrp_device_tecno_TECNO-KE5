#
# Copyright (C) 2022 The Android Open Source Project
# Copyright (C) 2026 TECNO KE5-GL TWRP Tree
#
# SPDX-License-Identifier: Apache-2.0
#

LOCAL_PATH := $(call my-dir)

ifeq ($(TARGET_DEVICE),ke5)
include $(call all-subdir-makefiles,$(LOCAL_PATH))
endif
