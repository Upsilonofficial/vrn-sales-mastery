# Role, permission hierarchy and security report

## Model
- **Roles** carry a level: Super Admin 100, Admin 75, Manager 50, Salesman 10. New roles can be added as rows, with no code change.
- **Effective permission** = Super Admin always true; otherwise (role default ∪ direct grant) − direct revoke. The account must be ACTIVE.
- **Permissions are granular:** 28 modules and 88 actions. View never implies Delete, Approve or Manage. Sensitive actions (delete, approve, reject, manage, delegate) need a confirmation step in the UI.
- **Delegation:** a non-Super-Admin can grant a permission only if all of the following hold:
  1. They hold `permissions.delegate`.
  2. They hold that permission themselves, with `can_delegate`.
  3. The target is strictly below their level.
  4. The target is inside their data scope.
  5. Only the Super Admin can hand out re-delegation rights (`can_delegate=true`). So a Manager can grant to Salesmen only if the Super Admin explicitly allowed it.
- **Data scope** is separate from permissions: self, the reporting chain (direct and indirect reports), and scopes by state, city, region, team, manager or employee. An Admin never sees the Super Admin or peers at their own level.

## Default role permissions (editable in the Admin Panel)
- **Admin:** everything except Admin, Role, System Settings, Backup and Permission management, and no Delete actions. Includes `permissions.view`.
- **Manager:** dashboard, employee/profile view, exam results, manager review view/approve/reject, performance, skill analytics, revision view, roleplay view, assignments view.
- **Salesman:** no management permissions. Self-service only.

## Security rules: how each is enforced

| Rule (S9F / S22) | Enforcement | Test |
|---|---|---|
| Backend enforcement, not hidden buttons | RLS on all 38 tables; RPCs re-check | SQL suite §5–7 |
| Users cannot change their own role or permissions | RPC refuses `target = caller`; column grants block role/status; a trigger reverts scope fields | §4, §5 |
| No privilege escalation | Delegation checks above; batch save is all-or-nothing | §6 |
| Every grant/revoke logged | `permission_*`, `role_permission_*` and `data_scope_*` audit events with before/after values | §6 |
| Audit logs cannot be edited | Statement trigger blocks UPDATE/DELETE/TRUNCATE for everyone | §8 |
| Last Super Admin protected | `LAST_SUPER_ADMIN` check in status and role changes; self status change blocked | §8 |
| Lockout recovery | Dashboard-owner SQL procedure in DEPLOYMENT_GUIDE §5 | Documented (owner-only) |
| Changes apply immediately | Checks read live tables on every call. Role change also revokes sessions. | §6 |
| Blocked attempts still logged | Savepoint exception handlers return `{ok:false}` | §5 |

## Residual risks
- A Super Admin account is all-powerful by design. Protect it with a strong password, and protect the Supabase dashboard with two-factor login.
- `can_see_user` is evaluated per row. Keep the number of employees per Admin scope reasonable (thousands are fine). Add indexes if it grows large.
