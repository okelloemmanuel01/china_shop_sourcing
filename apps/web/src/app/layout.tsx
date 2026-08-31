import type { Metadata, Viewport } from "next";
import { Outfit, Sora } from "next/font/google";
import { AuthProvider } from "@/lib/auth";
import { CartProvider } from "@/lib/cart";
import { NotificationProvider } from "@/lib/notifications";
import { SignInPromptProvider } from "@/lib/signInPrompt";
import { ViewportFix } from "@/components/ViewportFix";
import { EmailVerificationBanner } from "@/components/EmailVerificationBanner";
import "./globals.css";

const sora = Sora({
  subsets: ["latin"],
  variable: "--font-sora",
  display: "swap",
});

const outfit = Outfit({
  subsets: ["latin"],
  variable: "--font-outfit",
  display: "swap",
});

function metadataBase(): URL {
  const raw = process.env.NEXT_PUBLIC_SITE_URL?.trim();
  try {
    if (raw) return new URL(raw);
  } catch {
    // fall through
  }
  return new URL("http://localhost:3004");
}

export const viewport: Viewport = {
  themeColor: "#E53935",
  width: "device-width",
  initialScale: 1,
  maximumScale: 5,
  userScalable: true,
  viewportFit: "cover",
};

export const metadata: Metadata = {
  metadataBase: metadataBase(),
  title: "China Shop Sourcing — Global Procurement Solutions",
  description: "Source products from China with China Shop Sourcing",
  icons: {
    icon: [
      { url: "/favicon.ico" },
      { url: "/favicon-32.png", sizes: "32x32", type: "image/png" },
      { url: "/icon-192.png", sizes: "192x192", type: "image/png" },
    ],
    apple: "/apple-touch-icon.png",
  },
  openGraph: {
    title: "China Shop Sourcing — Global Procurement Solutions",
    description: "Source products from China with China Shop Sourcing",
    type: "website",
  },
};

export default function RootLayout({
  children,
}: Readonly<{ children: React.ReactNode }>) {
  return (
    <html lang="en">
      <head>
        <link rel="preload" href="/logo-192.png" as="image" />
      </head>
      <body className={`${sora.variable} ${outfit.variable} font-sans antialiased`}>
        <script
          dangerouslySetInnerHTML={{
            __html:
              '(function(){try{var m=document.querySelector(\'meta[name="viewport"]\');if(m){m.setAttribute("content","width=device-width, initial-scale=1, maximum-scale=1");setTimeout(function(){m.setAttribute("content","width=device-width, initial-scale=1, maximum-scale=5, user-scalable=yes, viewport-fit=cover");},80);}var p=location.pathname;if(p!=="/"&&p!=="/index.html")return;window.setTimeout(function(){if(document.documentElement.getAttribute("data-shop-booted")==="1")return;location.replace("/home/");},8000);}catch(e){}})();',
          }}
        />
        <ViewportFix />
        <AuthProvider>
          <SignInPromptProvider>
            <CartProvider>
              <NotificationProvider>
                <EmailVerificationBanner />
                {children}
              </NotificationProvider>
            </CartProvider>
          </SignInPromptProvider>
        </AuthProvider>
      </body>
    </html>
  );
}
