import { CefProvider } from "@shared/CefProvider";
import LoginTerminal from "./pages/LoginTerminal";

export default function App() {
  return (
    <CefProvider>
      <LoginTerminal />
    </CefProvider>
  );
}
