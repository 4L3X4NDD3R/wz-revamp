import { CefProvider } from "@shared/CefProvider";
import BackpackHUD from "./pages/BackpackHUD";

export default function App() {
  return (
    <CefProvider>
      <BackpackHUD />
    </CefProvider>
  );
}
