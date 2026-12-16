---
name: "CrisisTriage-AI — Tasarım Sistemi"
description: "Material 3 emergency-response and structural engineering design system for rapid post-earthquake building safety triage."
---

## Overview

CrisisTriage-AI is an AI-powered rapid structural damage assessment and post-earthquake building safety triage mobile application built with Flutter (Material 3). The design system conveys engineering authority, emergency clarity, and high-trust legibility under stressful outdoor field conditions.

- **Brand Personality:** Authoritative, clinical, urgent yet calm, and field-ready.
- **Target Audience:** Civil engineers, search-and-rescue (SAR) teams, and citizens conducting rapid post-earthquake structural inspections.
- **Design Style:** Modern Material 3 engineering utility — crisp off-white canvas (`#F8FAFC`), high-contrast deep slate ink (`#0F172A`), emergency crimson (`#B91C1C`) primary actions, 16px rounded cards, subtle elevation shadows, and large accessible touch targets (minimum 48px height).

## Colors

The palette anchors on a crisp off-white field background (`#F8FAFC`) and deep slate/navy typography (`#0F172A`) for maximum outdoor sunlight legibility. Emergency crimson (`#B91C1C`) drives primary actions, while semantic status colors—Critical Danger Red (`#DC2626`), Moderate Caution Amber (`#D97706`), and Safe Green (`#16A34A`)—are reserved strictly for structural triage states and never used decoratively. Every status color is paired with an icon and a Turkish text label.

```yaml
colors:
  primary: "#B91C1C"
  on-primary: "#FFFFFF"
  primary-dark: "#93000B"
  primary-container: "#FFEDEA"
  on-primary-container: "#690005"
  background: "#F8FAFC"
  on-background: "#0F172A"
  surface: "#FFFFFF"
  on-surface: "#0F172A"
  surface-container: "#F1F5F9"
  on-surface-container: "#0F172A"
  surface-variant: "#E2E8F0"
  on-surface-variant: "#283044"
  outline: "#6F778E"
  outline-variant: "#CBD5E1"
  critical-red: "#DC2626"
  on-critical-red: "#FFFFFF"
  critical-container: "#FFEDEA"
  on-critical-container: "#690005"
  caution-amber: "#D97706"
  caution-container: "#FFEDE3"
  on-caution-container: "#6E3900"
  safe-green: "#16A34A"
  safe-text: "#006E2D"
  safe-container: "#C5FFC8"
  on-safe-container: "#003914"
```

## Typography

A three-role technical pairing ensures instant scanning in field conditions: **Red Hat Text** for authoritative headings and card titles, **Instrument Sans** for crisp, legible Turkish UI copy and form controls, and **Red Hat Mono** for AI confidence percentages, timestamps, and structural coordinates. All metric values use `tabular-nums`.

```yaml
typography:
  display-lg:
    fontFamily: "Red Hat Text"
    fontSize: 36px
    fontWeight: 700
    lineHeight: 42px
    letterSpacing: -0.5px
  display-lg-mobile:
    fontFamily: "Red Hat Text"
    fontSize: 28px
    fontWeight: 700
    lineHeight: 34px
    letterSpacing: -0.25px
  headline-lg:
    fontFamily: "Red Hat Text"
    fontSize: 26px
    fontWeight: 700
    lineHeight: 32px
    letterSpacing: -0.25px
  headline-lg-mobile:
    fontFamily: "Red Hat Text"
    fontSize: 22px
    fontWeight: 700
    lineHeight: 28px
    letterSpacing: -0.2px
  headline-md:
    fontFamily: "Red Hat Text"
    fontSize: 20px
    fontWeight: 700
    lineHeight: 26px
    letterSpacing: 0px
  title-lg:
    fontFamily: "Red Hat Text"
    fontSize: 18px
    fontWeight: 600
    lineHeight: 24px
    letterSpacing: 0px
  title-md:
    fontFamily: "Red Hat Text"
    fontSize: 16px
    fontWeight: 600
    lineHeight: 22px
    letterSpacing: 0px
  body-lg:
    fontFamily: "Instrument Sans"
    fontSize: 16px
    fontWeight: 400
    lineHeight: 24px
    letterSpacing: 0px
  body-md:
    fontFamily: "Instrument Sans"
    fontSize: 14px
    fontWeight: 400
    lineHeight: 20px
    letterSpacing: 0px
  body-sm:
    fontFamily: "Instrument Sans"
    fontSize: 12px
    fontWeight: 500
    lineHeight: 16px
    letterSpacing: 0.1px
  label-lg:
    fontFamily: "Instrument Sans"
    fontSize: 15px
    fontWeight: 600
    lineHeight: 20px
    letterSpacing: 0.1px
  label-md:
    fontFamily: "Instrument Sans"
    fontSize: 13px
    fontWeight: 600
    lineHeight: 18px
    letterSpacing: 0.2px
  label-sm:
    fontFamily: "Instrument Sans"
    fontSize: 11px
    fontWeight: 700
    lineHeight: 14px
    letterSpacing: 0.4px
  mono-md:
    fontFamily: "Red Hat Mono"
    fontSize: 13px
    fontWeight: 500
    lineHeight: 18px
    letterSpacing: 0px
```

## Layout & Spacing

Mobile-first single-column fluid grid (`390px` viewport) with generous `16px` horizontal page margins and a strict `4px`/`8px` spacing scale. Interactive touch targets (buttons, switch rows, bottom navigation tabs, filter chips) maintain a minimum `48px` hit height for gloved or hurried outdoor field operation.

```yaml
spacing:
  xs: 4px
  sm: 8px
  md: 12px
  lg: 16px
  xl: 20px
  2xl: 24px
  3xl: 32px
```

## Elevation & Depth

Subtle Material 3 elevation separates interactive cards (`#FFFFFF`) from the off-white canvas (`#F8FAFC`) without heavy dark borders. Cards use a soft slate-tinted shadow (`0 2px 8px rgba(15, 23, 42, 0.06), 0 1px 2px rgba(15, 23, 42, 0.04)`) paired with a crisp `1px` `outline-variant` border where extra definition is needed in bright sunlight.

## Shapes

All primary cards, containers, and hero banners use a consistent `16px` (`rounded-lg`) corner radius. Buttons and input fields use `12px` (`rounded-md`), while status pills, filter chips, and role badges use pill (`rounded-full`) geometry.

```yaml
rounded:
  sm: 8px
  DEFAULT: 12px
  md: 12px
  lg: 16px
  xl: 24px
  full: 9999px
```

## Motion & Micro-interaction

Motion is crisp, immediate, and functional—never decorative. State changes on switches, chips, and buttons settle within `120ms`, while screen transitions and modal sheets enter smoothly at `240ms`.

```yaml
motion:
  state-change:
    duration: 120ms
    delay: 0ms
    timingFunction: ease-out
  surface-enter:
    duration: 240ms
    delay: 0ms
    timingFunction: cubic-bezier(0.2, 0, 0, 1)
```

## Voice & Content Strategy

All visible UI copy is written in clear, direct, formal-yet-accessible Turkish (`Türkçe`).

- **Tone of Voice:** Direct, calm, and actionable—especially on high-risk triage results (e.g., *"Yüksek Risk — Binayı Derhal Tahliye Edin"*).
- **Capitalisation:** Sentence case for survey questions and helper text; Title Case for screen headers, card titles, and primary CTA buttons; UPPERCASE for triage status pills (`KIRMIZI`, `SARI`, `YEŞİL`).
- **Action Labels:** Specific verb phrases (`Giriş Yap`, `Hasar Analizi Yap`, `Raporu Kaydet`, `Konum ile Paylaş`).
- **Numbers & Dates:** Turkish locale formatting (`15 Ara 2026, 14:20`, `%91` confidence).

## Components

Component implementations live as individual HTML sticker sheet files in
`components/`. Each file contains the canonical, styled HTML components with
`<!-- COMPONENT: name -->` comment markers. Read each file before use.

- **Button** → `@components/button.html` — `button-primary`, `button-icon`, `button-with-icon`
- **Card** → `@components/card.html` — `card-elevated`, `card-action`, `card-interactive`, `card-interactive-2`
- **Chip** → `@components/chip.html` — `chip-action`, `chip-input`, `chip-with-icon`
- **Input Field** → `@components/input-field.html` — `input-field-text`, `input-field-icon`
- **Toggle** → `@components/toggle.html` — `toggle-standard`, `toggle-label`, `toggle-description`
