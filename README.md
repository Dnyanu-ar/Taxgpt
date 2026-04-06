# TaxGPT

TaxGPT is a cross-platform Flutter application that helps users understand and plan Indian taxes with an AI-powered assistant, practical calculators, tax-saving scheme discovery, notification reminders, and document-driven retrieval (RAG) from uploaded PDFs.

---

## 1. Project Overview

### What this project does
TaxGPT combines five core capabilities into one app:

1. AI tax assistant chat with context-aware answers.
2. Tax calculators (Income Tax, GST, Property Tax).
3. Tax-saving schemes explorer with deadline awareness.
4. Deadline notifications (D-7, D-3, D-2, D-1, D-0 reminders).
5. PDF knowledge ingestion to improve answer grounding through retrieval.

### Problem it solves
Tax workflows are fragmented for many users:

1. Guidance is often spread across government portals, articles, and videos.
2. Users struggle with annual deadline tracking and timely action.
3. Generic AI answers can be inaccurate without domain context.
4. Personal documents (Form 16, scheme notes, tax reference PDFs) are hard to operationalize in normal chat assistants.

TaxGPT addresses this by centralizing guided tax help, practical tools, and context retrieval in one app experience.

### Real-world use cases

1. Salaried user compares old/new regime and asks filing questions.
2. Freelancer estimates GST impact for invoices and tax planning.
3. Family tracks deduction opportunities (80C/80D) and deadlines.
4. User uploads tax PDFs and asks targeted questions grounded in those documents.

### Why this project exists
The app is designed to make tax understanding and action-oriented planning easier for non-experts while still being useful for advanced users through retrieval-augmented AI and structured tools.

---

## 2. Features Breakdown

### 2.1 AI Assistant (RAG-enabled)
What users see:

1. Chat interface with suggested prompts.
2. AI responses that include source citations when context exists.

How it works internally:

1. User message enters `ChatScreen` in `lib/main.dart`.
2. `TaxRagService.retrieve()` ranks relevant chunks from `TaxKnowledgeBase`.
3. Context is assembled via `TaxRagService.buildContext()`.
4. `LlmChatService.generateReply()` calls external LLM endpoint.
5. If remote inference fails, fallback answer is generated from retrieved chunks.
6. Source note is appended via `buildSourceCitationNote()`.
7. Conversation is persisted via `ChatHistoryRepository`.

### 2.2 Knowledge Base (Built-in + Global + Personal)
What users see:

1. Better chat quality over time.
2. Personalization after document upload.

How it works internally:

1. Built-in static chunks are embedded in `TaxKnowledgeBase`.
2. Global chunks can be seeded from asset PDFs (`assests/Knowlegde/`).
3. Personal chunks are created from user-uploaded PDFs.
4. Data is cached locally (`SharedPreferences`) and synced with Firestore when available.

### 2.3 PDF Upload and Chunking
What users see:

1. Upload PDF option in knowledge base screen.
2. Bulk import option for local folder PDFs.

How it works internally:

1. `PdfService` extracts text using `syncfusion_flutter_pdf`.
2. Text is segmented with chunk length targets and overlap.
3. Keywords are extracted for lexical retrieval boosts.
4. Each chunk becomes a `TaxChunk` saved to knowledge base (personal/global scope).

### 2.4 Tax Calculators
What users see:

1. Income Tax calculator.
2. GST calculator.
3. Property Tax calculator.

How it works internally:

1. Each calculator is a dedicated stateful flow in `lib/main.dart`.
2. User inputs are parsed and validated.
3. Formula output is computed and rendered with summary cards.

### 2.5 Schemes + Deadline Notifications
What users see:

1. Tax-saving scheme cards.
2. Urgency filters.
3. Reminder notification automation.

How it works internally:

1. Schemes stream from Firestore (`tax_schemes`) with fallback data.
2. Deadlines are normalized to date-only for stable day calculations.
3. Notifications are scheduled at 9 AM IST at milestone offsets.
4. Android notification channel is created explicitly for reliability.

### 2.6 Authentication + Profile
What users see:

1. User login/signup and admin login.
2. Profile info and settings (including notification toggle).
3. Persistent theme mode.

How it works internally:

1. Firebase Auth handles sign-in/sign-up.
2. Profile data merges local cache + Firestore user profile.
3. Notification toggle persists in profile and immediately schedules/cancels reminders.
4. Theme is persisted via `SharedPreferences` and propagated app-wide.

---

## 3. Tech Stack Explanation

| Layer | Technology | Why used | How it is used in this project |
|---|---|---|---|
| UI | Flutter (Material 3) | Single codebase across platforms | App shell, navigation, themes, forms, calculators, chat UI |
| Language | Dart | Native language for Flutter | Business logic, service orchestration, state handling |
| Auth | Firebase Authentication | Managed auth with secure identity | User/admin login, current session checks |
| Database | Cloud Firestore | Real-time + document-based storage | User profiles, scheme catalog, chat history, KB chunks |
| Local cache | SharedPreferences | Fast local persistence | Theme mode, cached profile, local chunk cache |
| Notifications | flutter_local_notifications + timezone | Local reminders with scheduling control | D-7/D-3/D-2/D-1/D-0 deadline reminders in IST |
| File ingestion | file_picker + syncfusion_flutter_pdf | Cross-platform PDF import and text extraction | User uploads and global PDF seeding |
| AI retrieval | google_generative_ai embeddings | Semantic similarity ranking | Embedding-based reranking in hybrid retrieval |
| AI generation | Hugging Face Inference API (Mistral endpoint) | Text generation backend | Chat response generation with RAG context |
| Config | flutter_dotenv | Runtime key management | Reads `GEMINI_API_KEY` and `HF_TOKEN` |
| Utilities | image_picker, url_launcher, flutter_markdown | UX helpers | Profile image selection, external links, markdown rendering |

---

## 4. System Architecture

### 4.1 High-level architecture

```text
+--------------------+        +-----------------------------+
| Flutter UI Layer   |        | Local Device Layer          |
| (Screens + Widgets)|<------>| SharedPreferences cache     |
+---------+----------+        | Local notifications         |
			 |                   +-----------------------------+
			 |
			 v
+--------------------+        +-----------------------------+
| App Service Layer  |<------>| Firebase                    |
| Auth/Profile/Chat  |        | - Auth                      |
| RAG/PDF/Schemes    |        | - Firestore                 |
+---------+----------+        +-----------------------------+
			 |
			 v
+--------------------+        +-----------------------------+
| AI Layer           |        | Document Processing Layer   |
| HF text generation |        | PDF text extraction/chunking|
| Gemini embeddings  |        | Keyword extraction/indexing |
+--------------------+        +-----------------------------+
```

### 4.2 Data flow (step-by-step: chat request)

1. User sends message from chat input.
2. Chat screen captures message and creates an in-session record.
3. `TaxRagService` performs hybrid retrieval:
	1. lexical pre-ranking,
	2. semantic reranking (if embedding API available),
	3. diversity filtering by source.
4. Context string is built and sent with history to LLM endpoint.
5. LLM response is received, validated, and fallback logic applies if needed.
6. Sources are appended as citation notes.
7. Final response is rendered in UI and persisted in Firestore.

### 4.3 Data flow (PDF ingestion)

1. User picks PDF (or bulk import runs).
2. PDF bytes are parsed and text is extracted.
3. Text is split into chunks with overlap.
4. Chunk metadata and keywords are generated.
5. Chunks are saved to local cache and Firestore (`global` or `personal` scope).
6. Subsequent chat retrieval can use these chunks.

### 4.4 Service interactions

1. UI layer calls app services directly (no separate backend server).
2. Services communicate with Firestore/Auth and external AI APIs.
3. Local fallback paths are implemented for offline or API failure scenarios.

---

## 5. Folder / File Structure

### 5.1 Repository tree (important paths)

```text
Taxgpt/
├── lib/
│   ├── main.dart
│   ├── auth_service.dart
│   ├── user_auth_screen.dart
│   ├── admin_login_screen.dart
│   ├── firebase_options.dart
│   ├── firebase_db_service.dart
│   ├── firebase_schemes_service.dart
│   ├── chat_history_repository.dart
│   ├── llm_chat_service.dart
│   ├── tax_knowledge_base.dart
│   ├── tax_rag_service.dart
│   ├── pdf_service.dart
│   ├── pdf_upload_screen.dart
│   └── schemes_notification_screen.dart
├── assests/
│   └── Knowlegde/
│       └── *.pdf
├── test/
│   ├── widget_test.dart
│   └── extract_pdf_test.dart
├── android/
├── ios/
├── web/
├── windows/
├── macos/
├── linux/
├── extract_pdf_to_kb.dart
├── pubspec.yaml
├── firebase.json
├── analysis_options.yaml
└── README.md
```

### 5.2 Important file-by-file explanation

1. `lib/main.dart`
	1. App entrypoint and Firebase/bootstrap flow.
	2. Theme wrapper and global app theme definitions.
	3. Core navigation and major feature screens.
	4. Profile model/repository implementation.

2. `lib/auth_service.dart`
	1. Auth abstraction over Firebase Auth.
	2. Login/signup/admin-login/logout operations.

3. `lib/user_auth_screen.dart` and `lib/admin_login_screen.dart`
	1. Authentication UIs.
	2. Routes users/admins to app flows.

4. `lib/chat_history_repository.dart`
	1. Persistent message storage.
	2. Firestore-first load with SharedPreferences fallback migration.

5. `lib/llm_chat_service.dart`
	1. Builds prompt with system behavior and RAG context.
	2. Calls Hugging Face inference API.
	3. Handles warmup/network failures.

6. `lib/tax_knowledge_base.dart`
	1. Central chunk registry (built-in + global + personal).
	2. Local cache + Firestore synchronization logic.

7. `lib/tax_rag_service.dart`
	1. Retrieval pipeline:
		1. lexical scoring,
		2. embedding rerank,
		3. source diversification,
		4. context/citation building.

8. `lib/pdf_service.dart`
	1. PDF parsing and chunk generation.
	2. Keyword extraction and chunk insertion into knowledge base.

9. `lib/pdf_upload_screen.dart`
	1. User-facing upload and bulk import UI.

10. `lib/firebase_schemes_service.dart`
	1. Fetches schemes from Firestore.
	2. Provides robust fallback list.

11. `lib/schemes_notification_screen.dart`
	1. Schemes UI + deadline logic.
	2. Notification service initialization and scheduling.

12. `extract_pdf_to_kb.dart`
	1. Utility script to extract/print chunk stubs from PDFs.

13. `firebase.json` + `lib/firebase_options.dart`
	1. Firebase project metadata and platform options.

---

## 6. Installation & Setup Guide

### 6.1 Prerequisites

1. Flutter SDK (3.32+ recommended).
2. Dart SDK compatible with project constraints.
3. Firebase project (Auth + Firestore enabled).
4. Platform toolchains:
	1. Android Studio / SDK for Android,
	2. Xcode for iOS/macOS,
	3. Chrome for web.

### 6.2 Clone and install

```bash
git clone <your-repo-url>
cd Taxgpt
flutter pub get
```

### 6.3 Environment configuration

Create `.env` in repository root:

```env
GEMINI_API_KEY=your_gemini_embedding_api_key
HF_TOKEN=your_huggingface_inference_token
```

### 6.4 Firebase setup

1. Configure Firebase for your app IDs/platforms.
2. Ensure `lib/firebase_options.dart` matches your Firebase project.
3. Ensure `android/app/google-services.json` exists for Android.
4. Enable Email/Password sign-in in Firebase Auth.
5. Create Firestore database (production/test mode as needed).

### 6.5 Platform permissions

For `image_picker` and notifications, set required permissions:

1. Android manifest permissions for media/camera/notifications.
2. iOS `Info.plist` usage descriptions for camera/photo access.

### 6.6 Run app

```bash
flutter run
```

For web:

```bash
flutter run -d chrome
```

---

## 7. Usage Guide

### 7.1 First run workflow

1. Launch app.
2. Sign up or log in.
3. Open Chat tab and ask tax questions.
4. Optionally upload PDFs in Knowledge Base screen.
5. Use calculators for quick planning.
6. Review schemes and enable reminders.

### 7.2 Example user journeys

#### Journey A: Tax Q&A with citations

1. Ask: `What is 80C and what can I claim?`
2. App retrieves relevant chunks.
3. AI returns answer + source list.

Expected output:

1. Plain-language explanation.
2. Citation block showing chunk titles/IDs.

#### Journey B: Personal document grounding

1. Upload personal tax PDF.
2. Ask: `What does my uploaded document say about TDS rates?`
3. Retrieval includes personal chunks.
4. Response references uploaded content.

#### Journey C: Deadline reminders

1. Open schemes page.
2. Schedule notifications.
3. Receive reminders at D-7, D-3, D-2, D-1, and D-0.

---

## 8. API Documentation

This project is client-heavy and does not expose custom REST endpoints. It integrates with external services and Firestore collections.

### 8.1 External AI APIs

#### A) Hugging Face Inference API

Endpoint:

```text
POST https://api-inference.huggingface.co/models/mistralai/Mistral-7B-Instruct-v0.2
```

Headers:

```http
Authorization: Bearer <HF_TOKEN>
Content-Type: application/json
```

Request body example:

```json
{
  "inputs": "<prompt with retrieved context + conversation>",
  "parameters": {
	 "max_new_tokens": 500,
	 "return_full_text": false
  }
}
```

Response (typical):

```json
[
  {
	 "generated_text": "...assistant reply..."
  }
]
```

#### B) Gemini Embeddings API (via SDK)

Model used:

```text
text-embedding-004
```

Used in:

1. Semantic reranking of candidate chunks.

### 8.2 Firestore data model

#### Collection: `users`

Document ID: `uid`

Fields (profile):

1. `fullName`, `email`, `phone`, `financialYear`, `profilePhotoPath`, `gender`
2. `notificationsEnabled`, `itrsFiledCount`, `updatedAt`

Subcollection:

1. `pdf_chunks` for personal knowledge chunks.

#### Collection: `knowledge_base/global/pdf_chunks`

Global shared chunks extracted from bundled PDFs.

#### Collection: `tax_schemes`

Tax scheme records used by schemes screen.

#### Collection: `chat_histories`

Document ID: `userId`

Fields:

1. `messages` (array of maps)
2. `updatedAt`

---

## 9. Core Logic Explanation

### 9.1 Hybrid retrieval algorithm

`TaxRagService` combines lexical and semantic signals:

1. Query normalization and tokenization.
2. Lexical pre-score with:
	1. keyword boost,
	2. TF/IDF-like weighting,
	3. title-match bonus,
	4. coverage boost.
3. Candidate selection (top lexical subset).
4. Embedding-based cosine similarity rerank.
5. Blended score:

```text
blended = 0.65 * semanticScore + 0.35 * lexicalScore
```

6. Source diversification to avoid over-representing a single document.

### 9.2 Context building strategy

1. Select top diversified chunks.
2. Concatenate as `=== title [id] ===` sections.
3. Enforce max context characters to control token size.
4. Add explicit guidance to avoid hallucination.

### 9.3 PDF chunking strategy

1. Extract text.
2. Split by paragraphs/sentences.
3. Merge toward target chunk length.
4. Add overlap between chunks for continuity.
5. Split oversized segments by word windows.
6. Generate keywords for lexical retrieval quality.

### 9.4 Resilience strategy

1. If AI endpoint fails or warms up, generate grounded fallback from chunks.
2. If Firestore unavailable, use local caches/fallback data where possible.

---

## 10. Hardware Integration

Not applicable for this project.

Notes:

1. No sensors, serial modules, BLE devices, or embedded hardware are integrated.
2. Mobile capabilities used are camera/gallery access (`image_picker`) and local notifications.

---

## 11. Configuration Details

### 11.1 Environment variables

| Variable | Required | Purpose |
|---|---|---|
| `GEMINI_API_KEY` | Yes (for semantic rerank) | Generates embeddings for retrieval reranking |
| `HF_TOKEN` | Yes (for chat generation) | Auth token for Hugging Face inference endpoint |

### 11.2 Config files

1. `pubspec.yaml`
	1. Declares dependencies and assets (including `.env` and `assests/Knowlegde/`).
2. `firebase.json`
	1. Firebase platform mappings and project metadata.
3. `lib/firebase_options.dart`
	1. Generated Firebase runtime options per platform.
4. `analysis_options.yaml`
	1. Linting/static analysis configuration.

### 11.3 Notification scheduling configuration

Defined in `SchemeNotificationService`:

1. IST timezone (`Asia/Kolkata`).
2. Trigger time 09:00 local.
3. Reminder offsets `[7, 3, 2, 1, 0]` days before deadline.

---

## 12. Error Handling & Edge Cases

### 12.1 AI/Network failures

Handled by:

1. Timeout and HTTP status checks in `LlmChatService`.
2. Fallback answer generation from retrieved chunks.
3. Warm-up message handling for 503 model-loading responses.

### 12.2 Empty/invalid PDFs

Handled by:

1. Skip files with empty extraction output.
2. Return chunk count `0` when extraction cannot produce meaningful content.
3. User-facing snackbars for success/failure feedback.

### 12.3 Firestore unavailable

Handled by:

1. Local cache fallback for profile/chunks/chat.
2. Static fallback schemes list when scheme stream fails.

### 12.4 Notification safety

Handled by:

1. `kIsWeb` guards (notifications not attempted on web).
2. Permission requests before scheduling.
3. Cancel all pending reminders when notifications are disabled.

### 12.5 Common issues and fixes

| Issue | Likely cause | Fix |
|---|---|---|
| AI replies fail frequently | Missing/invalid `HF_TOKEN` | Verify `.env` and restart app |
| Retrieval quality is low | Missing `GEMINI_API_KEY` | Add key for semantic rerank |
| No notifications received | Permissions denied / battery restrictions | Re-enable permissions and disable aggressive battery optimization |
| Upload gives zero chunks | Scanned/image PDF without text layer | Use OCR-enabled/text PDF |
| Firebase auth fails | Firebase config mismatch | Regenerate `firebase_options.dart` and check project IDs |

---

## 13. Future Improvements

1. Replace single external generation endpoint with pluggable LLM provider abstraction.
2. Add server-side retrieval/indexing for larger document collections.
3. Implement OCR fallback for scanned PDFs.
4. Add role-based admin panel for scheme CRUD from app UI.
5. Add observability (analytics, tracing, error reporting).
6. Add unit and integration tests for retrieval and calculator correctness.
7. Add multi-language support (Hindi + regional languages).
8. Add confidence scoring and explanation tooltips in AI responses.

Scalability ideas:

1. Move heavy retrieval/embedding to backend service for large user volume.
2. Use vector DB for chunk retrieval at scale.
3. Introduce background jobs for chunk ingestion and deduplication.

---

## 14. Contribution Guide

### 14.1 Development workflow

1. Fork repository.
2. Create feature branch:

```bash
git checkout -b feat/your-feature-name
```

3. Install dependencies and run app.
4. Follow linting and formatting standards.
5. Add/adjust tests where relevant.
6. Commit with clear messages.
7. Open pull request with:
	1. problem statement,
	2. design/approach,
	3. screenshots (if UI changes),
	4. testing notes.

### 14.2 Coding standards

1. Keep service boundaries clear (UI vs data/retrieval logic).
2. Avoid embedding secrets in source files.
3. Preserve fallback behaviors for reliability.
4. Prefer incremental, testable changes.

### 14.3 Suggested PR checklist

1. `flutter analyze` passes.
2. `flutter test` passes.
3. No hardcoded secrets or tokens.
4. README/docs updated if architecture or setup changed.

---

## 15. License

No license file is currently present in this repository.

Recommended next step:

1. Add a `LICENSE` file (for example, MIT, Apache-2.0, or GPL-3.0) based on your distribution goals.

---

## Appendix: Quick Command Reference

```bash
# Install dependencies
flutter pub get

# Run app (default device)
flutter run

# Run web
flutter run -d chrome

# Analyze
flutter analyze

# Test
flutter test
```
