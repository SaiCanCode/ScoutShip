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
