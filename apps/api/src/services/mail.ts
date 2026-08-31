import nodemailer from "nodemailer";

export function maskEmail(email: string): string {
  const trimmed = email.trim();
  const at = trimmed.indexOf("@");
  if (at < 1) return trimmed;
  const user = trimmed.slice(0, at);
  const domain = trimmed.slice(at + 1);
  const keep = user.slice(0, 1);
  return `${keep}***@${domain}`;
}

function transporter() {
  const host = process.env.SMTP_HOST?.trim();
  const user = process.env.SMTP_USER?.trim();
  const pass = process.env.SMTP_PASS?.trim();
  if (host) {
    const port = Number(process.env.SMTP_PORT || 587);
    return nodemailer.createTransport({
      host,
      port,
      secure: process.env.SMTP_SECURE === "1" || port === 465,
      auth: user && pass ? { user, pass } : undefined,
    });
  }
  return nodemailer.createTransport({
    sendmail: true,
    newline: "unix",
    path: process.env.SENDMAIL_PATH || "/usr/sbin/sendmail",
  });
}

export async function sendMail(input: {
  to: string;
  subject: string;
  text: string;
  html?: string;
}) {
  const from =
    process.env.SMTP_FROM?.trim() ||
    process.env.SMTP_USER?.trim() ||
    "China Shop Sourcing <noreply@chinashopsourcing.shop>";
  try {
    const info = await transporter().sendMail({
      from,
      to: input.to,
      subject: input.subject,
      text: input.text,
      html: input.html ?? input.text.replace(/\n/g, "<br/>"),
    });
    console.info("sendMail ok:", input.to, info.messageId ?? "");
  } catch (err) {
    console.warn("sendMail failed:", err);
    throw new Error(
      "Could not send the verification email. Check SMTP settings or try again.",
    );
  }
}
