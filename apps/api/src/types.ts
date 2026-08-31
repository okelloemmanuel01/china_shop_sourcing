export type UserRole = "user" | "seller" | "admin";

export type ApiUser = {
  id: number;
  firebaseUid: string;
  name: string;
  email: string;
  phone?: string;
  role: UserRole;
};

declare global {
  namespace Express {
    interface Request {
      firebaseUid?: string;
      firebaseEmail?: string;
      firebaseName?: string;
      user?: ApiUser;
    }
  }
}
