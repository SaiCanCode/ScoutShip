package config

import "github.com/kelseyhightower/envconfig"

type Config struct {
	DatabaseURL       string `envconfig:"DATABASE_URL" required:"true"`
	ApifyToken        string `envconfig:"APIFY_TOKEN" required:"true"`
	JobbermanActorURL string `envconfig:"JOBBERMAN_ACTOR_URL" required:"true"`
	MailProvider      string `envconfig:"MAIL_PROVIDER" default:"log"`
	ResendAPIKey      string `envconfig:"RESEND_API_KEY"`
	MailAPIKey        string `envconfig:"MAIL_API_KEY"`
	MailFromAddress   string `envconfig:"MAIL_FROM_ADDRESS" default:"alerts@scoutship.ng"`
	JWTSecret         string `envconfig:"JWT_SECRET" required:"true"`
	GeminiAPIKey      string `envconfig:"GEMINI_API_KEY" required:"true"`
	AppBaseURL        string `envconfig:"APP_BASE_URL" default:"http://localhost:8080"`
}

func Load() (Config, error) {
	var c Config
	err := envconfig.Process("", &c)
	return c, err
}
