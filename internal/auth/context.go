package auth

import "context"

type ctxKey int

const (
	keyUserID ctxKey = iota
	keyRole
	keyCanRepost
)

func withIdentity(ctx context.Context, c Claims) context.Context {
	ctx = context.WithValue(ctx, keyUserID, c.UserID)
	ctx = context.WithValue(ctx, keyRole, c.Role)
	ctx = context.WithValue(ctx, keyCanRepost, c.CanRepost)
	return ctx
}

func UserIDFromContext(ctx context.Context) (int64, bool) {
	v, ok := ctx.Value(keyUserID).(int64)
	return v, ok
}

func RoleFromContext(ctx context.Context) (Role, bool) {
	v, ok := ctx.Value(keyRole).(Role)
	return v, ok
}

func CanRepostFromContext(ctx context.Context) (bool, bool) {
	v, ok := ctx.Value(keyCanRepost).(bool)
	return v, ok
}

// WithTestIdentity injects auth claims into a context for integration tests.
// It is not used by production code paths (the JWT middleware sets identity
// from verified tokens), but it lets handlers be tested directly without
// constructing a valid JWT.
func WithTestIdentity(ctx context.Context, userID int64, role Role, canRepost bool) context.Context {
	ctx = context.WithValue(ctx, keyUserID, userID)
	ctx = context.WithValue(ctx, keyRole, role)
	ctx = context.WithValue(ctx, keyCanRepost, canRepost)
	return ctx
}
