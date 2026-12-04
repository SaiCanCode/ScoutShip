package auth

import "github.com/golang-jwt/jwt/v5"

type Role string

const (
	RoleUser     Role = "user"
	RoleReviewer Role = "reviewer"
	RoleAdmin    Role = "admin"
)

// Claims is what we embed in the session token at login time. We bake
// role and can_repost in here so every request doesn't need a DB
// round-trip just to check permissions — see Known gaps in the plan
// doc if this needs revisiting (e.g. instant role revocation would
// require either short token TTLs or a DB check after all).
type Claims struct {
	UserID    int64 `json:"uid"`
	Role      Role  `json:"role"`
	CanRepost bool  `json:"can_repost"`
	jwt.RegisteredClaims
}
