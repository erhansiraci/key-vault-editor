# Architecture Design Analysis: Key Vault Editor Security & Code Review

> Generated: 2026-01-29
> Status: Planning - To be implemented

## 1. Document Understanding

Based on analyzing the existing Key Vault Editor codebase, this is a **macOS native application** for managing Azure Key Vault secrets. The request is to design a **code review flow** ensuring the app:
- Never exposes secrets
- Runs robustly as a "go-to tool" for secret management
- Maintains security throughout its lifecycle

---

## 2. Business Analysis

### Problem Statement
The Key Vault Editor handles sensitive Azure Key Vault secrets. Without proper security review processes, vulnerabilities could:
- Leak secrets through logs, crash reports, or clipboard
- Expose authentication tokens
- Allow unauthorized access to vaults

### Stakeholders
- **Developers**: Using the tool daily to manage secrets
- **Security Team**: Ensuring compliance and security standards
- **DevOps/Platform Teams**: Integrating into CI/CD workflows
- **Auditors**: Verifying security controls

### Business Goals
1. **Zero Secret Exposure**: No secrets in logs, crash reports, or memory dumps
2. **Robust Operations**: Handle errors gracefully without data loss
3. **Audit Trail**: Track all secret access and modifications
4. **Developer Trust**: Become the reliable tool for secret management

### Success Metrics
| Metric | Target |
|--------|--------|
| Secret exposure incidents | 0 |
| Crash-free sessions | 99.9% |
| Authentication failures handled gracefully | 100% |
| Code review coverage for security-critical paths | 100% |

### Risks and Mitigations
| Risk | Impact | Mitigation |
|------|--------|------------|
| Secrets logged accidentally | Critical | Automated secret detection in code review |
| Token leakage in crash reports | High | Sanitize all crash data |
| Clipboard exposure | Medium | Auto-clear clipboard after timeout |
| Memory scraping | Medium | Secure memory handling, minimize retention |

### Assumptions
- Developers have valid Azure AD credentials
- Network connectivity to Azure services
- macOS 13+ deployment target

---

## 3. Architecture Diagram

```mermaid
graph TB
    subgraph "User Layer"
        UI[SwiftUI Views]
        Editor[Native Text Editor]
    end

    subgraph "Application Layer"
        AppState[AppState<br/>Central State]
        AuthMgr[AuthManager<br/>MSAL Integration]
        SecretMgr[SecretManager]
        VaultMgr[KeyVaultManager]
        SubMgr[SubscriptionManager]
    end

    subgraph "Security Layer"
        SecretSanitizer[Secret Sanitizer]
        AuditLog[Audit Logger]
        ClipboardMgr[Clipboard Manager<br/>Auto-clear]
        MemoryGuard[Memory Guard<br/>Secure Strings]
    end

    subgraph "Network Layer"
        APIClient[API Client<br/>Actor-based]
        TokenCache[In-Memory<br/>Token Cache]
    end

    subgraph "External Services"
        AzureAD[Azure AD<br/>Authentication]
        AzureRM[Azure Resource Manager<br/>Subscriptions/Vaults]
        KeyVault[Azure Key Vault<br/>Secrets API]
    end

    UI --> AppState
    Editor --> AppState
    AppState --> AuthMgr
    AppState --> SecretMgr
    AppState --> VaultMgr
    AppState --> SubMgr

    SecretMgr --> SecretSanitizer
    SecretMgr --> AuditLog
    AppState --> ClipboardMgr
    SecretMgr --> MemoryGuard

    AuthMgr --> APIClient
    SecretMgr --> APIClient
    VaultMgr --> APIClient
    SubMgr --> APIClient

    AuthMgr --> TokenCache
    APIClient --> AzureAD
    APIClient --> AzureRM
    APIClient --> KeyVault
```

---

## 4. Component Breakdown

### Security Layer Components (New)

#### 4.1 Secret Sanitizer
**Purpose**: Prevent accidental secret exposure in logs and error messages

**Responsibilities**:
- Intercept all logging calls
- Detect and redact secret patterns
- Sanitize crash reports

**Key Interface**:
```swift
protocol SecretSanitizer {
    func sanitize(_ message: String) -> String
    func isSecretPattern(_ value: String) -> Bool
    func redact(_ secret: String) -> String  // Returns "***REDACTED***"
}
```

#### 4.2 Audit Logger
**Purpose**: Track all secret access for compliance

**Responsibilities**:
- Log secret reads (without values)
- Log modifications with timestamps
- Export audit trail

**Key Interface**:
```swift
protocol AuditLogger {
    func logSecretAccess(vaultName: String, secretName: String, action: AuditAction)
    func exportAuditLog(from: Date, to: Date) -> [AuditEntry]
}
```

#### 4.3 Memory Guard
**Purpose**: Secure handling of sensitive data in memory

**Responsibilities**:
- Zero-out secrets after use
- Minimize secret retention time
- Prevent swap file exposure

#### 4.4 Clipboard Manager (Existing - Enhanced)
**Purpose**: Auto-clear clipboard after copying secrets

**Current Implementation**: Settings allow 15s-5min timeout
**Enhancement**: Add visual countdown, ensure clearing on app quit

---

## 5. Sequence Diagrams

### 5.1 Secret Read Flow with Security Controls

```mermaid
sequenceDiagram
    participant User
    participant UI as EditorView
    participant State as AppState
    participant Audit as AuditLogger
    participant Sanitizer as SecretSanitizer
    participant API as SecretManager
    participant Vault as Azure Key Vault

    User->>UI: Select secret
    UI->>State: selectSecret(secret)
    State->>Audit: logSecretAccess(vault, secret, .read)
    State->>API: getSecretValue(vaultUri, secretName)
    API->>Vault: GET /secrets/{name}
    Vault-->>API: Secret value (encrypted TLS)
    API->>Sanitizer: Verify no logging of value
    API-->>State: SecretValue
    State->>UI: Display in editor

    Note over UI: Secret displayed<br/>Never logged
```

### 5.2 Copy to Clipboard Flow

```mermaid
sequenceDiagram
    participant User
    participant UI as EditorView
    participant Clip as ClipboardManager
    participant Audit as AuditLogger
    participant Timer as Auto-clear Timer

    User->>UI: Click "Copy"
    UI->>Audit: logSecretAccess(vault, secret, .copied)
    UI->>Clip: copySecure(secretValue)
    Clip->>Clip: Set clipboard content
    Clip->>Timer: Start countdown (30s default)
    Clip-->>UI: Show "Copied" confirmation

    Note over Timer: Countdown visible in UI

    Timer->>Timer: Wait for timeout
    Timer->>Clip: clearClipboard()
    Clip-->>UI: Show "Clipboard cleared"
```

### 5.3 Error Handling Flow (Sanitized)

```mermaid
sequenceDiagram
    participant API as APIClient
    participant Sanitizer as SecretSanitizer
    participant Logger as debugLog()
    participant UI as Error Alert

    API->>API: Request fails
    API->>Sanitizer: sanitize(errorMessage)
    Sanitizer->>Sanitizer: Detect patterns<br/>(tokens, secrets, keys)
    Sanitizer->>Sanitizer: Redact sensitive data
    Sanitizer-->>API: Sanitized message
    API->>Logger: Log sanitized error
    API->>UI: Show user-friendly error

    Note over Logger: Log contains NO secrets<br/>NO tokens, NO keys
```

---

## 6. Code Review Security Checklist

### Critical Review Points

```mermaid
graph LR
    subgraph "Code Review Gates"
        A[PR Submitted] --> B{Logging Check}
        B -->|Pass| C{Error Handling}
        B -->|Fail| X[Block: Secret in Log]
        C -->|Pass| D{Memory Handling}
        C -->|Fail| Y[Block: Unmasked Error]
        D -->|Pass| E{Crash Safety}
        D -->|Fail| Z[Block: Retained Secret]
        E -->|Pass| F[Approved]
        E -->|Fail| W[Block: Crash Exposure]
    end
```

### Automated Checks (CI/CD Integration)

| Check | Tool | Rule |
|-------|------|------|
| No `print()` with secrets | SwiftLint Custom | Detect `print(.*secret.*value)` |
| No raw token logging | grep/regex | Detect `token`, `accessToken` in logs |
| debugLog sanitization | Static analysis | All debugLog calls go through sanitizer |
| Clipboard timeout | Unit test | Verify auto-clear implementation |
| Error messages sanitized | Unit test | No credentials in error descriptions |

---

## 7. Data Flow Security Model

```mermaid
erDiagram
    SECRET_VALUE {
        string value "NEVER PERSISTED"
        string vaultUri
        string secretName
        datetime accessedAt
    }

    AUDIT_LOG {
        uuid id
        string vaultName
        string secretName
        string action "read|write|copy|delete"
        datetime timestamp
        string userId
    }

    TOKEN_CACHE {
        string scope "MEMORY ONLY"
        string token "MEMORY ONLY"
        datetime expiresAt
    }

    USER_SETTINGS {
        int clipboardTimeout
        bool autoFormatJSON
        string selectedDirectory
    }

    AUDIT_LOG ||--o{ SECRET_VALUE : "tracks access"
    TOKEN_CACHE ||--o{ SECRET_VALUE : "authorizes"
```

**Key Security Principle**: Secret values are NEVER persisted to disk. Only metadata (vault name, secret name) is logged.

---

## 8. Implementation Timeline

| Phase | Description | Key Deliverables | Dependencies |
|-------|-------------|------------------|--------------|
| **1** | Security Foundation | SecretSanitizer, AuditLogger protocols | None |
| **2** | Logging Hardening | Replace all `debugLog` with sanitized version | Phase 1 |
| **3** | Memory Security | SecureString wrapper, zero-on-dealloc | Phase 1 |
| **4** | Clipboard Enhancement | Visual countdown, quit-time clearing | None |
| **5** | Automated Checks | SwiftLint rules, CI integration | Phase 2 |
| **6** | Crash Report Sanitization | Strip secrets from crash logs | Phase 1, 3 |
| **7** | Audit Export | Export audit log as JSON/CSV | Phase 1 |

### Phase 1 Tasks: Security Foundation
- [ ] Create `SecretSanitizer` protocol and implementation
- [ ] Create `AuditLogger` protocol and implementation
- [ ] Define secret detection regex patterns
- [ ] Add sanitizer to APIClient response handling

### Phase 2 Tasks: Logging Hardening
- [ ] Audit all `debugLog()` call sites
- [ ] Wrap `debugLog` with sanitizer
- [ ] Remove any `print()` statements with sensitive data
- [ ] Add compile-time warning for raw logging

### Phase 3 Tasks: Memory Security
- [ ] Create `SecureString` type that zeros memory on dealloc
- [ ] Use `SecureString` for secret values in AppState
- [ ] Minimize secret retention time (clear after editor closes)
- [ ] Disable memory dumps in release builds

---

## 9. Technical Recommendations

### Architecture Pattern
**Current**: Single-process macOS app with actor-based concurrency
**Recommendation**: Keep current, add security layer as cross-cutting concern

### Security Hardening

```swift
// Recommended: Secure logging wrapper
func secureLog(_ message: String, file: String = #file, line: Int = #line) {
    let sanitized = SecretSanitizer.shared.sanitize(message)
    debugLog("[\(file):\(line)] \(sanitized)")
}

// Recommended: SecureString for secret values
final class SecureString {
    private var bytes: [UInt8]

    deinit {
        // Zero out memory before deallocation
        for i in 0..<bytes.count {
            bytes[i] = 0
        }
    }
}
```

### Monitoring & Observability
- **DO**: Log secret access events (vault, name, action, timestamp)
- **DO**: Log authentication events
- **DO NOT**: Log secret values, tokens, or credentials
- **DO NOT**: Include sensitive data in crash reports

### Performance Considerations
- Sanitization adds minimal overhead (regex matching)
- Audit logging is append-only, low impact
- Memory zeroing is O(n) but secrets are typically small

---

## 10. Questions & Clarifications

1. **Audit Log Retention**: How long should audit logs be retained? (Suggest: 90 days)

2. **Compliance Requirements**: Are there specific compliance frameworks to follow? (SOC2, ISO27001, etc.)

3. **Multi-user Support**: Should audit logs track which user accessed secrets, or is single-user sufficient?

4. **Export Format**: What format should audit log exports use? (JSON, CSV, or both?)

5. **Notification on Sensitive Actions**: Should the app notify/confirm before destructive actions like secret deletion?

---

## Summary

The security architecture adds a **Security Layer** as a cross-cutting concern:

1. **SecretSanitizer** - Prevents accidental logging of secrets
2. **AuditLogger** - Tracks all access for compliance
3. **MemoryGuard** - Secures in-memory handling
4. **Enhanced Clipboard** - Auto-clears with visual feedback

**Key Principle**: Secrets flow through the app but never persist or leak.
